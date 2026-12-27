extends Node
## Steam Frame: the menu's "3D capture", to show on a flat picture what the headset shows. The game stands while it is
## taken. Into XenogearsHD/captures/<n>/:
##   seen.png              the left eye as seen, lens blur included
##   left.png, right.png   each eye's picture as seen (dialogues and menus with it), without the lens blur
##   scene.png             the 3D alone, from between the eyes, at its full resolution
##   slice_00..NN.webp     the same at half size, without shadows, with the far plane at info.json's "far"[i]: a pixel's
##                         distance is the first slice where it differs from slice_00 (which holds almost nothing)
## The pictures are put together on a PC (an exploded view of the planes, a left/right GIF).

const FOLDER := "/storage/emulated/0/XenogearsHD/captures"
## The slices: from this to that, as a part of the focus distance (the leader's), evenly in ratio.
const SLICES := 32
const NEAREST := 0.25
const FARTHEST := 12.0

var scene_root := FOLDER


## host: main.gd; stereo: frame_stereo.gd. Returns the folder written, or "" on failure.
func take(host: Node, stereo: Node) -> String:
	var number := 1
	while DirAccess.dir_exists_absolute(scene_root.path_join(str(number))):
		number += 1
	var folder := scene_root.path_join(str(number))
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		return ""
	var view: SubViewport = stereo.view
	var game: Camera3D = host.get("camera")
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var seen := view.get_texture().get_image()
	# The lens off (frame_fx.gd), then two frames for it to show.
	host.set("capture_sharp", true)
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var left := view.get_texture().get_image()
	var right: Image = stereo.view_r.get_texture().get_image() if stereo.level > 0 else null
	host.set("capture_sharp", false)

	var port := SubViewport.new()
	port.size = view.size
	port.world_3d = view.find_world_3d()
	port.msaa_3d = Viewport.MSAA_4X
	port.anisotropic_filtering_level = view.anisotropic_filtering_level
	port.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(port)
	var camera := Camera3D.new()
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.fov = game.fov
	camera.near = game.near
	camera.far = game.far
	camera.environment = game.environment
	port.add_child(camera)
	camera.current = true
	var full: Image = await _shot(port)

	# The slices: nothing that would change with the far plane (shadows) or read the picture (the dust).
	var sun: DirectionalLight3D = host.get("sun")
	var dust: Node3D = host.get("dust_node")
	var shadows := sun != null and sun.shadow_enabled
	var dusty := dust != null and dust.visible
	if shadows:
		sun.shadow_enabled = false
	if dusty:
		dust.visible = false
	port.msaa_3d = Viewport.MSAA_DISABLED
	var focus: float = host.get("frame_depth")
	if focus <= 0.0:
		focus = 3.0
	var fars: Array[float] = [game.near * 1.5]
	for i in SLICES:
		fars.append(focus * NEAREST * pow(FARTHEST / NEAREST, float(i) / float(SLICES - 1)))
	fars.append(game.far)
	var slices: Array[Image] = []
	for far in fars:
		camera.far = far
		var slice: Image = await _shot(port)
		slice.resize(slice.get_width() / 2, slice.get_height() / 2, Image.INTERPOLATE_NEAREST)
		slices.append(slice)
	if shadows:
		sun.shadow_enabled = true
	if dusty:
		dust.visible = true
	port.queue_free()

	seen.save_png(folder.path_join("seen.png"))
	left.save_png(folder.path_join("left.png"))
	if right != null:
		right.save_png(folder.path_join("right.png"))
	full.save_png(folder.path_join("scene.png"))
	for i in slices.size():
		slices[i].save_webp(folder.path_join("slice_%02d.webp" % i))
	var file := FileAccess.open(folder.path_join("info.json"), FileAccess.WRITE)
	if file == null:
		return ""
	file.store_string(JSON.stringify({"far": fars, "near": game.near, "fov": game.fov, "focus": focus, "relief": stereo.level}))
	return folder


func _shot(port: SubViewport) -> Image:
	port.render_target_update_mode = SubViewport.UPDATE_ONCE
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	return port.get_texture().get_image()
