extends Node
## Steam Frame: the miniature effect as a lens blur, and the field's screen wave.
##
## The blur is the engine's depth of field on the two eyes' cameras: sharp at the leader's distance, growing with what is
## nearer or farther (not a mask at the top and bottom as on the phone). It works inside the 3D picture, so the 2D layer
## (dialogues, menus) stays sharp.
##
## The wave: a shader that reads the screen gives black on the headset, so while the field waves, each eye's 3D picture is
## drawn into a viewport of its own, then laid under the eye's 2D layer through the wave's grid, sampled as an ordinary
## texture (as F7 does). Without a wave the eye's viewport draws the 3D itself, as before.
##
## XenogearsHD/args.txt:  dof_amount=<strength of "strong", 0.02..0.4, 0.12>   dof_range=<half the sharp zone, as a part of
##                        the focus distance, 0.15>   wave_test=1: a made-up wave all the time, to check the headset
##                        without finding a waving scene.

const SHADER := """shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D picture : filter_linear, repeat_disable;
// The 320 x 224 screen the wave's corners are in pixels of.
uniform vec2 screen = vec2(320.0, 224.0);
varying vec2 shown_uv;

void vertex() {
	// main.gd's _wave_shader: the screen scaled to the window's height and centred, the sway eased off at the sides.
	vec2 size = 2.0 / abs(vec2(SCREEN_MATRIX[0][0], SCREEN_MATRIX[1][1]));
	float scale = size.y / screen.y;
	vec2 shown = UV;
	float half_visible = size.x / scale * 0.5;
	float eased = clamp(min(shown.x - (screen.x * 0.5 - half_visible), (screen.x * 0.5 + half_visible) - shown.x) / 32.0, 0.0, 1.0);
	vec2 at = shown + (VERTEX - shown) * eased;
	VERTEX = vec2(size.x * 0.5 + (at.x - screen.x * 0.5) * scale, at.y * scale);
	shown_uv = vec2(size.x * 0.5 + (shown.x - screen.x * 0.5) * scale, shown.y * scale) / size;
}

void fragment() {
	COLOR = vec4(texture(picture, shown_uv).rgb, 1.0);
}
"""

## The strength of "light" as a part of "strong".
const LIGHT := 0.5
## A battle: the depths its blur starts at and spreads over (main.gd far_blur gives the far scenery a depth beyond them;
## the rest of the battle keeps one under 1). Its strength is main.gd BATTLE_BLUR.
const FAR_FROM := 1.2
const FAR_OVER := 10.0
## Seconds the focus takes to follow the leader, about.
const FOLLOW := 0.35

## Set by main.gd: the wave's grid (null: no wave), the miniature menu's level (0..2) and its fade (0..1).
var wave: ArrayMesh
var blur_level := 0
var blur_fade := 0.0
var dof_amount := 0.12
var dof_range := 0.15
var focus := 0.0
var lens := CameraAttributesPractical.new()

var stereo: Node
var wave_test := false
var eyes: Array[Dictionary] = []
var test_mesh := ArrayMesh.new()
var test_time := 0.0


func _ready() -> void:
	# After frame_stereo.gd (1000), which places the two eyes' cameras.
	process_priority = 1001
	# The cheapest lens blur the engine has: with both eyes the town could not hold the headset's rate with the default.
	RenderingServer.camera_attributes_set_dof_blur_bokeh_shape(RenderingServer.DOF_BOKEH_BOX)
	RenderingServer.camera_attributes_set_dof_blur_quality(RenderingServer.DOF_BLUR_QUALITY_VERY_LOW, false)


## Once per eye, left first, before the game is added.
func add_eye(view: SubViewport) -> void:
	var scene := SubViewport.new()
	scene.size = view.size
	# The left eye's world for both: the right viewport is only joined to it later (frame_stereo.gd's watch).
	var first: SubViewport = view if eyes.is_empty() else eyes[0].view
	scene.world_3d = first.find_world_3d()
	scene.render_target_update_mode = SubViewport.UPDATE_DISABLED
	# A child of the eye's viewport: drawn before it.
	view.add_child(scene)
	var camera := Camera3D.new()
	scene.add_child(camera)

	var shader := Shader.new()
	shader.code = SHADER
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("picture", scene.get_texture())
	var layer := CanvasLayer.new()
	layer.layer = -128
	# This eye's own: frame_stereo.gd must not draw it in the other one.
	layer.set_meta("one_eye", true)
	layer.visible = false
	var node := MeshInstance2D.new()
	node.material = material
	layer.add_child(node)
	view.add_child(layer)
	eyes.append({"view": view, "scene": scene, "camera": camera, "layer": layer, "node": node})


## The GPU time of the 3D pictures drawn here, for the FPS counter.
func gpu_ms(measure: bool) -> float:
	var sum := 0.0
	for eye in eyes:
		if not (eye.layer as CanvasLayer).visible:
			continue
		var rid: RID = eye.scene.get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(rid, measure)
		sum += RenderingServer.viewport_get_measured_render_time_gpu(rid)
	return sum


func _process(delta: float) -> void:
	var mesh := wave
	if wave_test:
		test_time += delta
		_make_test_wave()
		mesh = test_mesh
	var waved: bool = mesh != null and mesh.get_surface_count() > 0
	var host: Node = stereo.host
	if host == null:
		return
	var game: Camera3D = host.get("camera")
	if game == null:
		return
	_set_lens(delta, host.get("frame_depth"), host.get("frame_lens_far"), (eyes[0].view as SubViewport).scaling_3d_scale)
	var cameras: Array = [game, stereo.camera_r]
	for i in eyes.size():
		var eye := eyes[i]
		var source: Camera3D = cameras[i]
		source.attributes = lens if lens.dof_blur_far_enabled and not host.get("capture_sharp") else null
		var on: bool = waved and (i == 0 or stereo.level > 0) and source.is_inside_tree()
		var view: SubViewport = eye.view
		var scene: SubViewport = eye.scene
		view.disable_3d = on
		(eye.layer as CanvasLayer).visible = on
		scene.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
		if not on:
			continue
		_copy_settings(view, scene)
		_copy_camera(source, eye.camera)
		(eye.node as MeshInstance2D).mesh = mesh


## The lens: focused at the distance main.gd gives (the leader's), eased so that it never jumps.
func _set_lens(delta: float, depth: float, far_only: bool, render_scale: float) -> void:
	if depth > 0.0:
		focus = depth if focus <= 0.0 else lerpf(focus, depth, 1.0 - exp(-delta / FOLLOW))
	var strength: float = [0.0, LIGHT, 1.0][blur_level] * blur_fade
	if far_only:
		strength = stereo.host.get("frame_battle_blur")
	var on := strength > 0.001 and focus > 0.0
	lens.dof_blur_near_enabled = on and not far_only
	lens.dof_blur_far_enabled = on
	if not on:
		return
	# The engine counts the blur in pixels of the 3D picture: scaled so that it looks the same at every "3D resolution".
	lens.dof_blur_amount = dof_amount * strength * render_scale
	if far_only:
		lens.dof_blur_far_distance = FAR_FROM
		lens.dof_blur_far_transition = FAR_OVER
		return
	lens.dof_blur_far_distance = focus * (1.0 + dof_range)
	lens.dof_blur_far_transition = focus * 0.6
	lens.dof_blur_near_distance = focus * (1.0 - dof_range)
	lens.dof_blur_near_transition = focus * 0.35


func _copy_settings(from: SubViewport, to: SubViewport) -> void:
	to.scaling_3d_mode = from.scaling_3d_mode
	to.scaling_3d_scale = from.scaling_3d_scale
	to.msaa_3d = from.msaa_3d
	to.screen_space_aa = from.screen_space_aa
	to.anisotropic_filtering_level = from.anisotropic_filtering_level
	to.texture_mipmap_bias = from.texture_mipmap_bias
	to.use_debanding = from.use_debanding
	to.mesh_lod_threshold = from.mesh_lod_threshold


func _copy_camera(from: Camera3D, to: Camera3D) -> void:
	to.keep_aspect = from.keep_aspect
	to.projection = from.projection
	to.fov = from.fov
	to.size = from.size
	to.frustum_offset = from.frustum_offset
	to.near = from.near
	to.far = from.far
	to.h_offset = from.h_offset
	to.v_offset = from.v_offset
	to.cull_mask = from.cull_mask
	to.environment = from.environment
	to.attributes = from.attributes
	to.global_transform = from.global_transform


func _surface(mesh: ArrayMesh, vertices: PackedVector2Array, uvs: PackedVector2Array) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)


## wave_test=1: cells of 16 pixels, wider than the screen so that the window is covered, swayed sideways by their line.
func _make_test_wave() -> void:
	var vertices := PackedVector2Array()
	var uvs := PackedVector2Array()
	for row in 28:
		for column in 34:
			var corners := [Vector2(column - 7, row) * Vector2(16, 8), Vector2(column - 6, row) * Vector2(16, 8),
				Vector2(column - 7, row + 1) * Vector2(16, 8), Vector2(column - 6, row + 1) * Vector2(16, 8)]
			for corner in [0, 1, 2, 1, 3, 2]:
				var shown: Vector2 = corners[corner]
				uvs.append(shown)
				vertices.append(shown + Vector2(4.0 * sin(shown.y * 0.08 + test_time * 4.0), 0.0))
	test_mesh.clear_surfaces()
	_surface(test_mesh, vertices, uvs)
