# Xenogears HD -> Android APK (arm64), on Windows, with the Android Studio SDK.
# Right-click > "Run with PowerShell", or in a terminal:  powershell -ExecutionPolicy Bypass -File build_android.ps1
#
# What you need first (see README_ANDROID.md):
#   - Android Studio, with in SDK Manager > SDK Tools: "NDK (Side by side)" and "CMake" 3.25 or newer
#   - Git and Python 3 in the PATH
# The script downloads Godot 4.7.2 and its export templates (~1.2 GB, once) into android\work.

param(
	[string]$Sdk = "$env:LOCALAPPDATA\Android\Sdk",
	[string]$Jdk = "C:\Program Files\Android\Android Studio\jbr",
	[string]$Keystore = "",
	# Steam Frame: the OpenXR version (virtual screen + controllers), XenogearsHD-frame.apk. Built with Gradle.
	[switch]$Frame,
	# Do not wait for Enter at the end (to chain other commands after the build). Errors still wait.
	[switch]$NoPause
)
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

$Here = $PSScriptRoot
$Repo = Split-Path -Parent $Here
$Port = Join-Path $Repo "port"
$Work = Join-Path $Here "work"
$GodotVersion = "4.7.2"
New-Item -ItemType Directory -Force $Work | Out-Null

function Step($text) { Write-Host ""; Write-Host "==> $text" -ForegroundColor Cyan }
function Fail($text) { Write-Host ""; Write-Host "ERROR: $text" -ForegroundColor Red; Read-Host "Press Enter to close"; exit 1 }
function Run($exe, [string[]]$arguments) {
	& $exe @arguments
	if ($LASTEXITCODE -ne 0) { Fail "$exe failed (code $LASTEXITCODE)" }
}

Step "Checking the tools"
foreach ($tool in "git", "python") {
	if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) { Fail "$tool not found in the PATH" }
}
if (-not (Test-Path "$Sdk\ndk")) { Fail "No NDK in $Sdk\ndk: Android Studio > SDK Manager > SDK Tools > NDK (Side by side)" }
if (-not (Test-Path "$Jdk\bin\java.exe")) { Fail "No Java in $Jdk (the JDK shipped with Android Studio). Run again with -Jdk <folder>" }
$Ndk = Get-ChildItem "$Sdk\ndk" -Directory | Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
$CmakeDir = Get-ChildItem "$Sdk\cmake" -Directory -ErrorAction SilentlyContinue |
	Where-Object { [version]$_.Name -ge [version]"3.25" } | Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
if (-not $CmakeDir) { Fail "No CMake 3.25+ in $Sdk\cmake: SDK Manager > SDK Tools > CMake (tick 'Show Package Details', take the newest)" }
$Cmake = Join-Path $CmakeDir.FullName "bin\cmake.exe"
$Ninja = Join-Path $CmakeDir.FullName "bin\ninja.exe"
Write-Host "NDK   : $($Ndk.FullName)"
Write-Host "CMake : $Cmake"
Write-Host "Java  : $Jdk"

Step "Sources: Weltall v1.0.3 (+ the port's patches) and godot-cpp 4.5"
$Weltall = Join-Path $Port "weltall"
if (-not (Test-Path "$Weltall\Source")) {
	Run git @("clone", "https://github.com/Roman215/Weltall.git", $Weltall)
	Push-Location $Weltall
	Run git @("checkout", "-b", "xeno-local", "v1.0.3")
	$patches = Get-ChildItem "$Port\patches\weltall\*.patch" | Sort-Object Name | ForEach-Object { $_.FullName }
	Run git (@("-c", "user.name=xeno", "-c", "user.email=xeno@local", "am") + $patches)
	Pop-Location
}
$GodotCpp = Join-Path $Port "bridge\godot-cpp"
if (-not (Test-Path "$GodotCpp\CMakeLists.txt")) {
	Run git @("clone", "--depth", "1", "--branch", "godot-4.5-stable", "https://github.com/godotengine/godot-cpp.git", $GodotCpp)
}

Step "Building the bridge for Android arm64 (the first time: 15 to 30 min)"
$Build = Join-Path $Port "bridge\build-android"
Run $Cmake @("-S", "$Port\bridge", "-B", $Build, "-G", "Ninja", "-DCMAKE_MAKE_PROGRAM=$Ninja",
	"-DCMAKE_TOOLCHAIN_FILE=$($Ndk.FullName)\build\cmake\android.toolchain.cmake",
	"-DANDROID_ABI=arm64-v8a", "-DANDROID_PLATFORM=android-29", "-DCMAKE_BUILD_TYPE=Release")
Run $Cmake @("--build", $Build, "--target", "xeno_bridge")
$So = Join-Path $Port "game\bin\libxeno_bridge.android.arm64.so"
if (-not (Test-Path $So)) { Fail "The library $So was not produced" }
Write-Host "OK : $So"

Step "Godot $GodotVersion and its export templates"
$GodotDir = Join-Path $Work "godot"
$Godot = Join-Path $GodotDir "Godot_v$GodotVersion-stable_win64_console.exe"
$Base = "https://github.com/godotengine/godot/releases/download/$GodotVersion-stable"
if (-not (Test-Path $Godot)) {
	New-Item -ItemType Directory -Force $GodotDir | Out-Null
	Invoke-WebRequest "$Base/Godot_v$GodotVersion-stable_win64.exe.zip" -OutFile "$Work\godot.zip" -UseBasicParsing
	Expand-Archive "$Work\godot.zip" $GodotDir -Force
	Remove-Item "$Work\godot.zip"
	# Self-contained mode: this editor's settings and templates stay in android\work\godot\editor_data.
	New-Item -ItemType File -Force (Join-Path $GodotDir "_sc_") | Out-Null
}
$Templates = Join-Path $GodotDir "editor_data\export_templates\$GodotVersion.stable"
if (-not (Test-Path "$Templates\android_release.apk")) {
	Write-Host "Downloading the export templates (~1 GB)..."
	Invoke-WebRequest "$Base/Godot_v$GodotVersion-stable_export_templates.tpz" -OutFile "$Work\templates.zip" -UseBasicParsing
	Expand-Archive "$Work\templates.zip" "$Work\templates_tmp" -Force
	New-Item -ItemType Directory -Force $Templates | Out-Null
	Move-Item "$Work\templates_tmp\templates\*" $Templates -Force
	Remove-Item "$Work\templates.zip", "$Work\templates_tmp" -Recurse -Force
}

Step "Signing key (made once, then always the same one)"
# Every update of the APK must be signed with the SAME key, or Android refuses to install it over the previous one
# (INSTALL_FAILED_UPDATE_INCOMPATIBLE) and the app has to be uninstalled first. So the key lives OUTSIDE this folder:
#   -Keystore <file> or $env:XENO_KEYSTORE, else %USERPROFILE%\.xenogears-hd\xenogears.keystore
# (its password: $env:XENO_KEYSTORE_PASS, else "xenogears", the alias is "xeno"). BACK THIS FILE UP and never publish it:
# if it is lost, nobody can update the app without uninstalling it.
if (-not $Keystore) { $Keystore = if ($env:XENO_KEYSTORE) { $env:XENO_KEYSTORE } else { Join-Path $HOME ".xenogears-hd\xenogears.keystore" } }
$KeystorePass = if ($env:XENO_KEYSTORE_PASS) { $env:XENO_KEYSTORE_PASS } else { "xenogears" }
New-Item -ItemType Directory -Force (Split-Path $Keystore) | Out-Null
$OldKeystore = Join-Path $Work "xenogears.keystore"   # where the first versions of this script made it
if (-not (Test-Path $Keystore) -and (Test-Path $OldKeystore)) {
	Copy-Item $OldKeystore $Keystore
	Write-Host "Kept the key already made by earlier builds: $Keystore" -ForegroundColor Yellow
}
if (-not (Test-Path $Keystore)) {
	Run "$Jdk\bin\keytool.exe" @("-genkeypair", "-v", "-keystore", $Keystore, "-alias", "xeno", "-keyalg", "RSA",
		"-keysize", "2048", "-validity", "10000", "-storepass", $KeystorePass, "-keypass", $KeystorePass,
		"-dname", "CN=Xenogears HD, O=Xenogears HD port")
	Write-Host "NEW signing key: $Keystore  -> back it up now. Phones that have an APK signed by another key must uninstall it once." -ForegroundColor Yellow
}

Step "Exporting the APK"
# The alias table ships inside the APK (res://data); it is a copy of port\data, made here.
New-Item -ItemType Directory -Force "$Port\game\data" | Out-Null
Copy-Item "$Port\data\sprite_alias_table.csv" "$Port\game\data\" -Force
# Godot takes the SDK, the JDK and the key from these variables (no need to open the editor).
$env:ANDROID_HOME = $Sdk
$env:JAVA_HOME = $Jdk
$env:GODOT_ANDROID_KEYSTORE_RELEASE_PATH = $Keystore
$env:GODOT_ANDROID_KEYSTORE_RELEASE_USER = "xeno"
$env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD = $KeystorePass
$Game = Join-Path $Port "game"
$Preset = "Android"
$Out = Join-Path $Here "XenogearsHD.apk"
if ($Frame) {
	$Preset = "SteamFrame"
	$Out = Join-Path $Here "XenogearsHD-frame.apk"
	# Godot's Gradle (8.11) cannot run on Java 24 or newer ("Unsupported class file major version 69" = Java 25),
	# which recent Android Studio versions ship. Use $Jdk if it is 17 to 23, else a portable JDK 21 in android\work.
	$GradleJdk = $Jdk
	$Major = 0
	$Release = Join-Path $Jdk "release"
	if ((Test-Path $Release) -and ((Get-Content $Release -Raw) -match 'JAVA_VERSION="(\d+)')) { $Major = [int]$Matches[1] }
	if ($Major -lt 17 -or $Major -gt 23) {
		$JdkDir = Join-Path $Work "jdk21"
		$Found = Get-ChildItem $JdkDir -Directory -ErrorAction SilentlyContinue | Where-Object { Test-Path "$($_.FullName)\bin\java.exe" } | Select-Object -First 1
		if (-not $Found) {
			Write-Host "$Jdk is Java $Major : downloading a portable JDK 21 (Eclipse Temurin, about 200 MB, once)..." -ForegroundColor Yellow
			Invoke-WebRequest "https://api.adoptium.net/v3/binary/latest/21/ga/windows/x64/jdk/hotspot/normal/eclipse" -OutFile "$Work\jdk21.zip" -UseBasicParsing
			Expand-Archive "$Work\jdk21.zip" $JdkDir -Force
			Remove-Item "$Work\jdk21.zip"
			$Found = Get-ChildItem $JdkDir -Directory | Where-Object { Test-Path "$($_.FullName)\bin\java.exe" } | Select-Object -First 1
		}
		if (-not $Found) { Fail "No JDK 21 in $JdkDir" }
		$GradleJdk = $Found.FullName
	}
	Write-Host "Java for Gradle : $GradleJdk"
	# No Gradle daemon: it stays alive after the build and holds the console, and Godot waits for it ("[ DONE ] export").
	$env:GRADLE_OPTS = "-Dorg.gradle.daemon=false -Dorg.gradle.project.kotlin.compiler.execution.strategy=in-process"
	$env:JAVA_HOME = $GradleJdk
	# Godot saved the first Java path it saw in its own settings and gives that one to Gradle: update it.
	Get-ChildItem (Join-Path $GodotDir "editor_data") -Filter "editor_settings-4*.tres" -ErrorAction SilentlyContinue | ForEach-Object {
		$Lines = @(Get-Content $_.FullName -Encoding UTF8 | Where-Object { $_ -notmatch '^export/android/java_sdk_path\s*=' })
		$Lines += 'export/android/java_sdk_path = "' + $GradleJdk.Replace("\", "/") + '"'
		[IO.File]::WriteAllLines($_.FullName, [string[]]$Lines)
	}
	# Godot's Gradle project, unpacked from the export templates as the editor's "Install Android Build Template" does.
	$Android = Join-Path $Game "android"
	$Stamp = Join-Path $Android ".build_version"
	if (-not (Test-Path $Stamp) -or (Get-Content $Stamp -TotalCount 1) -ne "$GodotVersion.stable") {
		if (Test-Path $Android) { Remove-Item $Android -Recurse -Force }
		New-Item -ItemType Directory -Force "$Android\build" | Out-Null
		Expand-Archive (Join-Path $Templates "android_source.zip") "$Android\build" -Force
		New-Item -ItemType File -Force "$Android\build\.gdignore" | Out-Null
		Set-Content $Stamp "$GodotVersion.stable" -Encoding ascii
	}
	$Gradle = Join-Path $Android "build\build.gradle"
	$Hook = 'apply from: "../../frame/launcher.gradle"'
	if (-not (Select-String -Path $Gradle -SimpleMatch $Hook -Quiet)) { Add-Content $Gradle "`n$Hook" -Encoding ascii }
	Write-Host "Gradle build: the first one downloads about 1 GB and takes several minutes." -ForegroundColor Yellow
}
if (Test-Path $Out) { Remove-Item $Out -Force }
Write-Host "('XenoCore not declared' / 'xeno_bridge.dll' errors during the import and the export are expected:" -ForegroundColor Yellow
Write-Host " the Windows bridge is not built here, only the Android one matters.)" -ForegroundColor Yellow
# The headless import may crash AFTER it has finished (the author's note in docs/BUILD.md): its exit code is ignored.
& $Godot --headless --path $Game --import
Run $Godot @("--headless", "--path", $Game, "--export-release", $Preset, $Out)
if (-not (Test-Path $Out)) { Fail "No APK produced: look at the messages above" }

Write-Host ""
Write-Host "APK ready: $Out" -ForegroundColor Green
if ($Frame) { Write-Host "Send it to the headset with the SteamOS Devkit Client (no lepton-show-flatscreen file beside it)." }
else { Write-Host "Copy it to the phone and install it (see README_ANDROID.md for the XenogearsHD folder)." }
if (-not $NoPause) { Read-Host "Press Enter to close" }
