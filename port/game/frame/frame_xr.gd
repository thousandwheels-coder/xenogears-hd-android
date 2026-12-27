extends Node3D
## Steam Frame (OpenXR): the game, unchanged, runs inside a SubViewport of its own; the headset shows it on a virtual screen
## (an OpenXR quad layer) and the two controllers play the PS1 pad (frame_pad.gd). Only the "SteamFrame" export preset
## starts here (run/main_scene.frame in project.godot).
##
## XenogearsHD/args.txt:  screen_width=<metres, 2.4>   screen_distance=<metres, 2.2>   hz=<headset refresh, 90>

const ARGS_FILE := "/storage/emulated/0/XenogearsHD/args.txt"
const PICTURE := Vector2i(1920, 1080)

var screen_width := 2.4
var screen_distance := 2.2
var wanted_hz := 90.0

var xr: XRInterface
var origin: XROrigin3D
var head: XRCamera3D
var screen: OpenXRCompositionLayerQuad
var view: SubViewport
var pad: Node
var recenter_wanted := true
var recenter_wait := 30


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

	view = SubViewport.new()
	view.size = PICTURE
	view.own_world_3d = true
	view.gui_embed_subwindows = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)

	screen = OpenXRCompositionLayerQuad.new()
	screen.quad_size = Vector2(screen_width, screen_width * PICTURE.y / PICTURE.x)
	screen.position = Vector3(0.0, 1.3, -screen_distance)
	origin.add_child(screen)
	screen.layer_viewport = view

	# The pad before the game: it has read the controllers when the game asks for them, in the same frame.
	pad = load("res://frame/frame_pad.gd").new()
	pad.left = left
	pad.right = right
	pad.screen = screen
	pad.view = view
	add_child(pad)

	_start_xr()

	var game: Node = load("res://main.tscn").instantiate()
	pad.host = game
	pad.bits = game.PAD
	game.set("frame_pad", pad)
	view.add_child(game)
	pad.build_dot()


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
	recenter_wanted = true
	recenter_wait = 30
	print("frame: focussed, refresh rates %s, asked %s" % [rates, best])


func _process(_delta: float) -> void:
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
	print("frame: screen placed, head at %s" % head.position)
