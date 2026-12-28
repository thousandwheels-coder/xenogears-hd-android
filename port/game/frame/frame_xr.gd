extends Node3D
## Steam Frame (OpenXR): the game, unchanged, runs inside a SubViewport of its own; the headset shows it on a virtual screen
## (an OpenXR quad layer) and the two controllers play the PS1 pad (frame_pad.gd). Only the "SteamFrame" export preset
## starts here (run/main_scene.frame in project.godot).
##
## XenogearsHD/args.txt:  screen_width=<metres, 2.4>   screen_distance=<metres, 2.2>   hz=<headset refresh, 90>
##                        screen_res=<height in pixels of the virtual screen's picture, 900>
##                        stereo=0..3 and stereo_focus=: the relief (frame_stereo.gd)
##                        dof_amount= dof_range= wave_test=1: the lens blur and the screen wave (frame_fx.gd)
##                        screen_mesh=1|0: the screen is a mesh in the headset's scene (1) or OpenXR quad layers (0)
##                        eye_res=<size of the headset's own picture with the mesh screen, 0.8..1.6, 1.3>
##                        screen_copy=1|0: the headset is given a copy of the finished picture (1), or the game's own
##                        viewport (0; the 2D over the 3D glitched that way on the Frame)

const ARGS_FILE := "/storage/emulated/0/XenogearsHD/args.txt"
## The second pass (screen_copy, and F7 on the Frame): the finished picture drawn once more, with the curve of main.gd's _dark_shader, read as an ordinary
## texture. Reading the screen from a shader (main.gd's own way) gave a black picture on the headset.
const DARK_SHADER := """shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform float strength = 0.0;
void fragment() {
	vec3 c = texture(TEXTURE, UV).rgb;
	float y = max(c.r, max(c.g, c.b));
	float lifted = y + strength * y * pow(1.0 - y, 8.0);
	COLOR = vec4(y > 0.0 ? c * (lifted / y) : c, 1.0);
}
"""

## The virtual screen as a flat mesh in the headset's own scene, in place of the OpenXR quad layers (test against the
## square flashes seen on the Frame). Each eye samples its own picture.
const MESH_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D left_eye : source_color, filter_linear, repeat_disable;
uniform sampler2D right_eye : source_color, filter_linear, repeat_disable;
uniform bool relief = false;
// The viewport's picture has no mipmaps and is finer than the eye's: four taps spread over the pixel smooth it.
vec3 smoothed(sampler2D picture, vec2 uv) {
	vec2 x = dFdx(uv);
	vec2 y = dFdy(uv);
	return 0.25 * (textureLod(picture, uv + 0.125 * x + 0.375 * y, 0.0).rgb + textureLod(picture, uv - 0.125 * x - 0.375 * y, 0.0).rgb
			+ textureLod(picture, uv + 0.375 * x - 0.125 * y, 0.0).rgb + textureLod(picture, uv - 0.375 * x + 0.125 * y, 0.0).rgb);
}

void fragment() {
	if (relief && VIEW_INDEX == VIEW_RIGHT) {
		ALBEDO = smoothed(right_eye, UV);
	} else {
		ALBEDO = smoothed(left_eye, UV);
	}
}
"""

var screen_mesh := true
var mesh_screen: MeshInstance3D
var mesh_material: ShaderMaterial
## The headset's picture, around the mesh screen, as a multiple of the size it recommends (args.txt eye_res=).
var eye_res := 1.3
var screen_width := 2.4
var screen_distance := 2.2
var wanted_hz := 90.0
var picture := Vector2i(1600, 900)
var screen_copy := true

var xr: XRInterface
var origin: XROrigin3D
var head: XRCamera3D
var screen: OpenXRCompositionLayerQuad
var view: SubViewport
var out: SubViewport
var dark_material: ShaderMaterial
var screen_r: OpenXRCompositionLayerQuad
var view_r: SubViewport
var out_r: SubViewport
var stereo: Node
var fx: Node
var wave_test := false
var dof_amount := 0.12
var dof_range := 0.15
var dark_strength := 0.0
var args_stereo := -1
var args_focus := 0.85
var pad: Node
var recenter_wanted := true
var recenter_wait := 30
## Startup order. The headset's runtime has crashed the game while it was still starting VR (at random, never with
## OpenXR off): the game, whose load blocks for some seconds, is added only once the headset has given it the focus,
## and the controllers are read PAD_DELAY after that. Until then only the empty action set "idle" is synced (Godot
## reports an error each frame with no active set at all).
## The focus given at a start is often taken back within a second, then given for good some seconds later. When that fell
## into the game's load, the runtime crashed as the controllers were first read (2 starts of 10, 28.12.2026: a null
## pointer in vrclient.so, CInputFilter_JoystickSettings under xrSyncActions). So the load waits for a focus held
## SETTLE seconds without a break.
const FOCUS_TIMEOUT := 20.0
const SETTLE := 1.5
const PAD_DELAY := 3.0
var focused := false
var loaded := false
var pads_on := false
var pad_wait := 0.0


func _ready() -> void:
	_read_args()
	origin = XROrigin3D.new()
	add_child(origin)
	head = XRCamera3D.new()
	origin.add_child(head)
	var left := _controller("left_hand")
	var right := _controller("right_hand")

	# Black around the screen. The game's own environment stays in the game's own world.
	var around := Environment.new()
	around.background_mode = Environment.BG_COLOR
	around.background_color = Color.BLACK
	var world_environment := WorldEnvironment.new()
	world_environment.environment = around
	add_child(world_environment)

	var shader := Shader.new()
	shader.code = DARK_SHADER
	dark_material = ShaderMaterial.new()
	dark_material.shader = shader

	# The left eye's picture (both eyes' with the relief off), and the right eye's.
	view = _game_viewport()
	view.own_world_3d = true
	view.gui_embed_subwindows = true
	out = _copy_of(view)
	view_r = _game_viewport()
	out_r = _copy_of(view_r)

	screen = _quad(view, 1)
	screen_r = _quad(view_r, 2)
	screen_r.eye_visibility = OpenXRCompositionLayer.EYE_VISIBILITY_RIGHT
	if screen_mesh:
		_build_mesh_screen()

	stereo = load("res://frame/frame_stereo.gd").new()
	stereo.view = view
	stereo.view_r = view_r
	stereo.screen_width = screen_width
	stereo.focus_part = args_focus
	stereo.read_level(args_stereo)
	stereo.camera_r = Camera3D.new()
	view_r.add_child(stereo.camera_r)
	add_child(stereo)
	_apply_screens()

	# The screen wave and the miniature blur (before the game, which sets them).
	fx = load("res://frame/frame_fx.gd").new()
	fx.stereo = stereo
	fx.wave_test = wave_test
	fx.dof_amount = dof_amount
	fx.dof_range = dof_range
	add_child(fx)
	fx.add_eye(view)
	fx.add_eye(view_r)

	# The pad before the game: it has read the controllers when the game asks for them, in the same frame.
	pad = load("res://frame/frame_pad.gd").new()
	pad.left = left
	pad.right = right
	pad.screen = screen
	pad.view = view
	pad.xr_scene = self
	add_child(pad)

	_start_xr()

	if xr != null and xr.is_initialized():
		await _wait_for_headset()

	var game: Node = load("res://main.tscn").instantiate()
	pad.host = game
	pad.bits = game.PAD
	game.set("frame_pad", pad)
	stereo.host = game
	stereo.watch()
	view.add_child(game)
	pad.build_dot()
	loaded = true


## "Loading" on the screen until the game has kept the headset's focus for SETTLE seconds (or FOCUS_TIMEOUT has passed).
func _wait_for_headset() -> void:
	# One on each eye's picture.
	var notes: Array[Label] = []
	for target in [view, view_r]:
		var note := Label.new()
		note.text = "Loading..."
		note.add_theme_font_size_override("font_size", 48)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		note.size = Vector2(picture)
		target.add_child(note)
		notes.append(note)
	var began := Time.get_ticks_msec()
	var held := 0.0
	while held < SETTLE and Time.get_ticks_msec() < began + int(FOCUS_TIMEOUT * 1000.0):
		await get_tree().process_frame
		held = held + minf(get_process_delta_time(), 0.1) if focused else 0.0
	print("frame: loading the game, focus %s held %.1f s, waited %.1f s" % [focused, held, (Time.get_ticks_msec() - began) / 1000.0])
	for note in notes:
		note.queue_free()


func _game_viewport() -> SubViewport:
	var made := SubViewport.new()
	made.size = picture
	made.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	return made


## The second pass of a picture (screen_copy, or F7 on). The picture's viewport is its child, so that it is drawn first.
func _copy_of(source: SubViewport) -> SubViewport:
	var made := SubViewport.new()
	made.size = picture
	made.disable_3d = true
	made.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(made)
	made.add_child(source)
	var rect := TextureRect.new()
	rect.texture = source.get_texture()
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.size = Vector2(picture)
	rect.material = dark_material
	made.add_child(rect)
	return made


func _quad(source: SubViewport, order: int) -> OpenXRCompositionLayerQuad:
	var made := OpenXRCompositionLayerQuad.new()
	made.quad_size = Vector2(screen_width, screen_width * picture.y / picture.x)
	made.position = Vector3(0.0, 1.3, -screen_distance)
	made.sort_order = order
	origin.add_child(made)
	if not screen_mesh:
		made.layer_viewport = source
	return made


func _build_mesh_screen() -> void:
	var shader := Shader.new()
	shader.code = MESH_SHADER
	mesh_material = ShaderMaterial.new()
	mesh_material.shader = shader
	var quad := QuadMesh.new()
	quad.size = screen.quad_size
	mesh_screen = MeshInstance3D.new()
	mesh_screen.mesh = quad
	mesh_screen.material_override = mesh_material
	mesh_screen.transform = screen.transform
	origin.add_child(mesh_screen)
	# The quad layers stay for the pointer's ray, but are not shown.
	screen.visible = false


## For the FPS counter: the rate the headset runs at, and those it offers.
func hz_label() -> String:
	if xr == null:
		return "- Hz"
	var offered: Array = xr.get_available_display_refresh_rates()
	var eye: Vector2 = xr.get_render_target_size()
	return "%.0f Hz of %s | oeil %.0fx%.0f" % [xr.display_refresh_rate, offered.map(func(rate): return int(round(rate))), eye.x, eye.y]


## F7's strength, 0 = off.
func set_dark(strength: float) -> void:
	dark_strength = strength
	dark_material.set_shader_parameter("strength", strength)
	_apply_screens()


## The menu's "3D relief".
func next_stereo() -> String:
	stereo.next_level()
	_apply_screens()
	return stereo.label()


## Which viewport each eye's layer shows, and which are drawn.
func _apply_screens() -> void:
	var relief: bool = stereo.level > 0
	screen.eye_visibility = OpenXRCompositionLayer.EYE_VISIBILITY_LEFT if relief else OpenXRCompositionLayer.EYE_VISIBILITY_BOTH
	screen_r.visible = relief and not screen_mesh
	if screen_mesh:
		mesh_material.set_shader_parameter("relief", relief)
	_show_on(screen, view, out, true)
	_show_on(screen_r, view_r, out_r, relief)


func _show_on(layer: OpenXRCompositionLayerQuad, source: SubViewport, copy: SubViewport, drawn: bool) -> void:
	var copied := screen_copy or dark_strength > 0.0
	var shown: SubViewport = copy if copied else source
	if screen_mesh:
		mesh_material.set_shader_parameter("left_eye" if layer == screen else "right_eye", shown.get_texture())
	elif layer.layer_viewport != shown:
		layer.layer_viewport = shown
	# The layer changes the update mode of the viewports it takes and leaves.
	source.render_target_update_mode = SubViewport.UPDATE_ALWAYS if drawn else SubViewport.UPDATE_DISABLED
	copy.render_target_update_mode = SubViewport.UPDATE_ALWAYS if drawn and copied else SubViewport.UPDATE_DISABLED


func _controller(tracker: String) -> XRController3D:
	var controller := XRController3D.new()
	controller.tracker = tracker
	controller.pose = "aim"
	origin.add_child(controller)
	return controller


func _read_args() -> void:
	for line in FileAccess.get_file_as_string(ARGS_FILE).split("\n"):
		for word in line.get_slice("#", 0).strip_edges().split(" ", false):
			var pair := word.split("=", true, 1)
			if pair.size() < 2:
				continue
			match pair[0]:
				"screen_width":
					screen_width = clampf(float(pair[1]), 0.8, 8.0)
				"screen_distance":
					screen_distance = clampf(float(pair[1]), 0.8, 10.0)
				"screen_res":
					var height := clampi(int(pair[1]), 480, 1440)
					picture = Vector2i(height * 16 / 9, height)
				"stereo":
					args_stereo = int(pair[1])
				"stereo_focus":
					args_focus = clampf(float(pair[1]), 0.4, 1.5)
				"dof_amount":
					dof_amount = clampf(float(pair[1]), 0.02, 0.4)
				"dof_range":
					dof_range = clampf(float(pair[1]), 0.02, 0.6)
				"wave_test":
					wave_test = pair[1] == "1"
				"eye_res":
					eye_res = clampf(float(pair[1]), 0.8, 1.6)
				"screen_mesh":
					screen_mesh = pair[1] != "0"
				"screen_copy":
					screen_copy = pair[1] != "0"
				"hz":
					wanted_hz = clampf(float(pair[1]), 60.0, 144.0)


func _start_xr() -> void:
	xr = XRServer.find_interface("OpenXR")
	if xr == null or not xr.is_initialized():
		push_warning("frame: OpenXR is not running: the picture is shown flat in the window")
		var flat := TextureRect.new()
		flat.texture = view.get_texture()
		flat.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		flat.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		flat.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(flat)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	xr.set_action_set_active("xeno", false)
	xr.session_visible.connect(_on_focus_lost)
	if screen_mesh:
		xr.set("render_target_size_multiplier", eye_res)
	get_viewport().use_xr = true
	xr.session_focussed.connect(_on_focus)
	xr.pose_recentered.connect(func() -> void: recenter_wanted = true)
	print("frame: OpenXR running, quad layer native: %s" % screen.is_natively_supported())


func _on_focus() -> void:
	var rates: Array = xr.get_available_display_refresh_rates()
	var best := 0.0
	for rate in rates:
		if best == 0.0 or absf(rate - wanted_hz) < absf(best - wanted_hz):
			best = rate
	if best > 0.0:
		xr.display_refresh_rate = best
	focused = true
	pad_wait = 0.0
	recenter_wanted = true
	recenter_wait = 30
	print("frame: focussed, refresh rates %s, asked %s" % [rates, best])


## The headset's menu is over the game.
func _on_focus_lost() -> void:
	print("frame: focus lost" if focused else "frame: visible, no focus yet")
	focused = false
	pads_on = false
	xr.set_action_set_active("xeno", false)


func _process(delta: float) -> void:
	if loaded and focused and not pads_on:
		# A frame that blocked (the load) does not count for more than a tenth of a second.
		pad_wait += minf(delta, 0.1)
		if pad_wait >= PAD_DELAY:
			pads_on = true
			xr.set_action_set_active("xeno", true)
			print("frame: controllers on")
	if pad.take_recenter():
		recenter_wanted = true
		recenter_wait = 0
	if not recenter_wanted:
		return
	# The head's pose is not known in the first frames of a session.
	if recenter_wait > 0:
		recenter_wait -= 1
		return
	if head.position == Vector3.ZERO:
		return
	recenter_wanted = false
	var forward := -head.transform.basis.z
	forward.y = 0.0
	if forward.length() < 0.1:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	screen.transform = Transform3D(Basis(Vector3.UP, atan2(-forward.x, -forward.z)), head.position + forward * screen_distance)
	screen_r.transform = screen.transform
	if mesh_screen != null:
		mesh_screen.transform = screen.transform
	print("frame: screen placed, head at %s" % head.position)
