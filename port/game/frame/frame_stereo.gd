extends Node
## Steam Frame: the "window" view in relief. The game's viewport is the left eye's picture, its camera moved half the
## eyes' distance to the left; a second viewport looks at the same 3D world from the right and draws the same canvases
## (the 2D layer, the menus) over it, which therefore stand on the screen itself. Each eye has its own quad layer.
##
## The frustums are slid back so that both eyes agree at the focus distance: what is there stands on the screen, what is
## farther goes behind it, what is nearer comes out. The focus is a little in front of the leader (the game's frame_depth).
##
## XenogearsHD/args.txt:  stereo=0..3 (off, light, medium, strong; else the menu's last choice, strong at first)
##                        stereo_focus=<focus distance as a part of the leader's, 0.85>

const NAMES := ["off", "light", "medium", "strong"]
## How far apart the two pictures show the farthest point, as a part of the screen's width.
const PARALLAX := [0.0, 0.008, 0.015, 0.022]
## Never more than this many metres on the virtual screen: beyond the eyes' own distance they would have to diverge.
const MAX_APART := 0.055
const LEVEL_FILE := "/storage/emulated/0/XenogearsHD/stereo.txt"
## Seconds the focus takes to follow the leader, about.
const FOLLOW := 0.35

var level := 3
var focus_part := 0.85
var screen_width := 2.4
var host: Node
var view: SubViewport
var view_r: SubViewport
var camera_r: Camera3D
var focus := 0.0
var layers: Array[CanvasLayer] = []


func _ready() -> void:
	# After the game's own _process, which sets the camera of the frame.
	process_priority = 1000


## Before the game is added to the left viewport: every CanvasLayer it makes is drawn in the right one too.
func watch() -> void:
	view_r.world_2d = view.find_world_2d()
	view_r.world_3d = view.find_world_3d()
	get_tree().node_added.connect(_on_node_added)


func _on_node_added(node: Node) -> void:
	if node is CanvasLayer and view.is_ancestor_of(node) and not node.has_meta("one_eye"):
		var canvas: RID = node.get_canvas()
		RenderingServer.viewport_attach_canvas(view_r.get_viewport_rid(), canvas)
		layers.append(node)


func label() -> String:
	return "3D relief: " + NAMES[level]


func read_level(args_level: int) -> void:
	var kept := FileAccess.get_file_as_string(LEVEL_FILE).strip_edges()
	if args_level >= 0:
		level = clampi(args_level, 0, NAMES.size() - 1)
	elif kept.is_valid_int():
		level = clampi(int(kept), 0, NAMES.size() - 1)


func next_level() -> void:
	level = (level + 1) % NAMES.size()
	var file := FileAccess.open(LEVEL_FILE, FileAccess.WRITE)
	if file != null:
		file.store_string("%d\n" % level)


func _process(delta: float) -> void:
	if host == null:
		return
	var camera: Camera3D = host.get("camera")
	if camera == null:
		return
	if level == 0:
		if camera.projection != Camera3D.PROJECTION_PERSPECTIVE:
			camera.projection = Camera3D.PROJECTION_PERSPECTIVE
			camera.position = Vector3.ZERO
		return
	_mirror()
	var depth: float = host.get("frame_depth")
	if depth > 0.0:
		var wanted := depth * focus_part
		focus = wanted if focus <= 0.0 else lerpf(focus, wanted, 1.0 - exp(-delta / FOLLOW))
	var tall := tan(deg_to_rad(camera.fov) * 0.5)
	var wide := tall * float(view.size.x) / float(view.size.y)
	var parallax: float = minf(PARALLAX[level], MAX_APART / screen_width)
	# The eyes' distance in the scene's units.
	var apart := 2.0 * parallax * focus * wide
	var slide := 0.0 if focus <= 0.0 else apart * 0.5 * camera.near / focus
	_eye(camera, camera, -apart * 0.5, slide, tall)
	_eye(camera_r, camera, apart * 0.5, -slide, tall)


func _eye(eye: Camera3D, game: Camera3D, x: float, slide: float, tall: float) -> void:
	eye.keep_aspect = Camera3D.KEEP_HEIGHT
	eye.set_frustum(2.0 * game.near * tall, Vector2(slide, 0.0), game.near, game.far)
	eye.position = Vector3(x, 0.0, 0.0)


## The right viewport drawn as the left one is: its settings (the menu's "3D resolution") and its canvases' order.
func _mirror() -> void:
	view_r.scaling_3d_mode = view.scaling_3d_mode
	view_r.scaling_3d_scale = view.scaling_3d_scale
	view_r.msaa_3d = view.msaa_3d
	view_r.screen_space_aa = view.screen_space_aa
	view_r.anisotropic_filtering_level = view.anisotropic_filtering_level
	view_r.canvas_item_default_texture_filter = view.canvas_item_default_texture_filter
	var rid := view_r.get_viewport_rid()
	layers = layers.filter(func(layer): return is_instance_valid(layer))
	for i in layers.size():
		var layer := layers[i]
		if not layer.is_inside_tree():
			continue
		RenderingServer.viewport_set_canvas_stacking(rid, layer.get_canvas(), layer.layer, i)
		RenderingServer.viewport_set_canvas_transform(rid, layer.get_canvas(), layer.transform)
