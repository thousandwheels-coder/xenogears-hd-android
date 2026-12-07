#!/usr/bin/env bash
# Xenogears HD -> Android APK (arm64), on Linux.
#   bash build_android.sh
# Needs: git, python3, cmake 3.25+, ninja, curl, unzip, a JDK 17+ (JAVA_HOME), the Android SDK with an NDK
#   (ANDROID_HOME, by default ~/Android/Sdk; the NDK in $ANDROID_HOME/ndk/<version> or ANDROID_NDK_HOME).
# The script downloads Godot 4.7.2 and its export templates (~1.2 GB, once) into android/work.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(dirname "$HERE")"
PORT="$REPO/port"
WORK="$HERE/work"
GODOT_VERSION=4.7.2
mkdir -p "$WORK"

step() { printf '\n\033[36m==> %s\033[0m\n' "$1"; }
fail() { printf '\n\033[31mERROR: %s\033[0m\n' "$1"; exit 1; }

step "Checking the tools"
for tool in git python3 cmake ninja curl unzip; do
	command -v "$tool" >/dev/null || fail "$tool not found"
done
ANDROID_HOME="${ANDROID_HOME:-$HOME/Android/Sdk}"
NDK="${ANDROID_NDK_HOME:-$(ls -d "$ANDROID_HOME"/ndk/* 2>/dev/null | sort -V | tail -1)}"
[ -f "$NDK/build/cmake/android.toolchain.cmake" ] || fail "NDK not found (ANDROID_NDK_HOME or $ANDROID_HOME/ndk/<version>)"
[ -n "${JAVA_HOME:-}" ] && [ -x "$JAVA_HOME/bin/keytool" ] || fail "JAVA_HOME must point to a JDK 17+"
echo "NDK  : $NDK"; echo "SDK  : $ANDROID_HOME"; echo "Java : $JAVA_HOME"; cmake --version | head -1

step "Sources: Weltall v1.0.3 (+ the port's patches) and godot-cpp 4.5"
if [ ! -d "$PORT/weltall/Source" ]; then
	git clone https://github.com/Roman215/Weltall.git "$PORT/weltall"
	git -C "$PORT/weltall" checkout -b xeno-local v1.0.3
	git -C "$PORT/weltall" -c user.name=xeno -c user.email=xeno@local am "$PORT"/patches/weltall/*.patch
fi
if [ ! -f "$PORT/bridge/godot-cpp/CMakeLists.txt" ]; then
	git clone --depth 1 --branch godot-4.5-stable https://github.com/godotengine/godot-cpp.git "$PORT/bridge/godot-cpp"
fi

step "Building the bridge for Android arm64 (the first time: 15 to 30 min)"
cmake -S "$PORT/bridge" -B "$PORT/bridge/build-android" -G Ninja \
	-DCMAKE_TOOLCHAIN_FILE="$NDK/build/cmake/android.toolchain.cmake" \
	-DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM=android-29 -DCMAKE_BUILD_TYPE=Release
cmake --build "$PORT/bridge/build-android" --target xeno_bridge
SO="$PORT/game/bin/libxeno_bridge.android.arm64.so"
[ -f "$SO" ] || fail "$SO was not produced"

step "Godot $GODOT_VERSION and its export templates"
GODOT_DIR="$WORK/godot"
GODOT="$GODOT_DIR/Godot_v${GODOT_VERSION}-stable_linux.x86_64"
BASE="https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable"
if [ ! -x "$GODOT" ]; then
	mkdir -p "$GODOT_DIR"
	curl -fL -o "$WORK/godot.zip" "$BASE/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip"
	unzip -oq "$WORK/godot.zip" -d "$GODOT_DIR" && rm "$WORK/godot.zip"
	touch "$GODOT_DIR/._sc_"   # self-contained mode: settings and templates in android/work/godot/editor_data
fi
TEMPLATES="$GODOT_DIR/editor_data/export_templates/${GODOT_VERSION}.stable"
if [ ! -f "$TEMPLATES/android_release.apk" ]; then
	curl -fL -o "$WORK/templates.tpz" "$BASE/Godot_v${GODOT_VERSION}-stable_export_templates.tpz"
	rm -rf "$WORK/templates_tmp" && unzip -q "$WORK/templates.tpz" -d "$WORK/templates_tmp"
	mkdir -p "$TEMPLATES" && mv "$WORK/templates_tmp/templates/"* "$TEMPLATES/"
	rm -rf "$WORK/templates.tpz" "$WORK/templates_tmp"
fi

step "Signing key (made once, then always the same one)"
# Every update of the APK must be signed with the SAME key, or Android refuses to install it over the previous one
# (INSTALL_FAILED_UPDATE_INCOMPATIBLE). So the key lives OUTSIDE this folder: $XENO_KEYSTORE, else ~/.xenogears-hd/xenogears.keystore
# (password $XENO_KEYSTORE_PASS, else "xenogears"; alias "xeno"). BACK THIS FILE UP and never publish it.
KEYSTORE="${XENO_KEYSTORE:-$HOME/.xenogears-hd/xenogears.keystore}"
KEYPASS="${XENO_KEYSTORE_PASS:-xenogears}"
mkdir -p "$(dirname "$KEYSTORE")"
if [ ! -f "$KEYSTORE" ] && [ -f "$WORK/xenogears.keystore" ]; then   # where the first versions of this script made it
	cp "$WORK/xenogears.keystore" "$KEYSTORE" && echo "Kept the key already made by earlier builds: $KEYSTORE"
fi
if [ ! -f "$KEYSTORE" ]; then
	"$JAVA_HOME/bin/keytool" -genkeypair -v -keystore "$KEYSTORE" -alias xeno -keyalg RSA \
		-keysize 2048 -validity 10000 -storepass "$KEYPASS" -keypass "$KEYPASS" -dname "CN=Xenogears HD, O=Xenogears HD port"
	echo "NEW signing key: $KEYSTORE -> back it up now."
fi

step "Exporting the APK"
# The alias table ships inside the APK (res://data); it is a copy of port/data, made here.
mkdir -p "$PORT/game/data" && cp "$PORT/data/sprite_alias_table.csv" "$PORT/game/data/"
export ANDROID_HOME JAVA_HOME
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$KEYSTORE" GODOT_ANDROID_KEYSTORE_RELEASE_USER=xeno GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$KEYPASS"
echo "('XenoCore not declared' errors during the import and the export are expected: only the Android bridge matters.)"
"$GODOT" --headless --path "$PORT/game" --import || true   # may crash after it has finished (docs/BUILD.md)
"$GODOT" --headless --path "$PORT/game" --export-release Android "$HERE/XenogearsHD.apk"
[ -f "$HERE/XenogearsHD.apk" ] || fail "no APK produced"
printf '\n\033[32mAPK ready: %s\033[0m\n' "$HERE/XenogearsHD.apk"
