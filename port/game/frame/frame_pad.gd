extends Node
## The Steam Frame's controllers as the PS1 pad. main.gd reads take(), stick() and view_push() as it reads a gamepad.
##
## Right hand: A = Cross, B = Circle, X = Square, Y = Triangle, menu = Start. Left hand: d-pad, view = Select.
## Bumpers = L1 / R1, triggers = L2 / R2, left stick = move, right stick = camera (on unless turned off in F1 > Controls),
## right stick click = camera back.
## Left stick click = the port's menu; while it (or the F1 panel) is open, the right controller points at the screen,
## the trigger clicks, the right stick scrolls and B closes. Both grips held = screen brought back in front of you.
##
## Quest-style controllers (the runtime's fallback profile) have no d-pad and no bumpers: the grips are L1 / R1, the left
## hand's X / Y are Square / Triangle and the right stick click is Select.

const PRESS := 0.55
const RECENTER_SECONDS := 0.7
const ACTIONS := {
	"a": "cross", "b": "circle", "x": "square", "y": "triangle", "menu": "start", "view": "select",
	"dpad_up": "up", "dpad_down": "down", "dpad_left": "left", "dpad_right": "right",
}

var left: XRController3D
var right: XRController3D
var screen: OpenXRCompositionLayerQuad
var view: SubViewport
var host: Node
var xr_scene: Node
var bits: Dictionary = {}

var held := 0
var latch := 0
var muted := false
var menu_was := false
var click_was := false
var reset_was := false
var close_was := false
var grips_held := 0.0
var recenter := false
var scroll_wait := 0.0
var pointer := Vector2(-1, -1)
var dot: Control


func take() -> int:
	var out := held | latch
	latch = 0
	return out


## The left stick, x right and y down as a gamepad gives it.
func stick() -> Vector2:
	if muted or _ui_open():
		return Vector2.ZERO
	var value := left.get_vector2("stick")
	return Vector2(value.x, -value.y)


func view_push() -> Vector2:
	if muted or _ui_open():
		return Vector2.ZERO
	var value := right.get_vector2("stick")
	return Vector2(value.x, -value.y)


func take_recenter() -> bool:
	var out := recenter
	recenter = false
	return out


func build_dot() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 128
	view.add_child(layer)
	dot = Control.new()
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.visible = false
	dot.draw.connect(func() -> void:
		dot.draw_circle(Vector2.ZERO, 11.0, Color(0, 0, 0, 0.7))
		dot.draw_circle(Vector2.ZERO, 7.0, Color(1, 1, 1)))
	layer.add_child(dot)


func _pressed(action: String) -> bool:
	return left.is_button_pressed(action) or right.is_button_pressed(action)


func _ui_open() -> bool:
	if host == null:
		return false
	var menu: Control = host.get("touch_menu")
	return bool(host.get("cheat_open")) or (menu != null and menu.visible)


func _process(delta: float) -> void:
	if host == null:
		return
	# Both grips held: the screen comes back in front.
	if left.get_float("grip") > PRESS and right.get_float("grip") > PRESS:
		if grips_held >= 0.0:
			grips_held += delta
			if grips_held >= RECENTER_SECONDS:
				recenter = true
				grips_held = -1.0
	else:
		grips_held = 0.0

	var menu_now := left.is_button_pressed("stick_click")
	if menu_now and not menu_was:
		_toggle_menu()
	menu_was = menu_now

	var reset_now := right.is_button_pressed("stick_click")
	if reset_now and not reset_was and not _ui_open():
		host.set("view_reset", true)
	reset_was = reset_now

	if _ui_open():
		_point(delta)
		_release_pad()
		muted = true
		return
	dot.visible = false
	if click_was:
		_click(false)

	var now := _buttons()
	# A button still held from the menu (B that closed it) does not reach the game.
	if muted:
		if now == 0:
			muted = false
		_release_pad()
		return
	latch |= now & ~held
	held = now


func _release_pad() -> void:
	held = 0
	latch = 0


func _buttons() -> int:
	var names: Array[String] = []
	for action in ACTIONS:
		if _pressed(action):
			names.append(ACTIONS[action])
	if left.is_button_pressed("bumper"):
		names.append("l1")
	if right.is_button_pressed("bumper"):
		names.append("r1")
	if left.get_float("trigger") > PRESS:
		names.append("l2")
	if right.get_float("trigger") > PRESS:
		names.append("r2")
	if right.is_button_pressed("select_alt"):
		names.append("select")
	var out := 0
	for name in names:
		if bits.has(name):
			out |= 1 << bits[name]
	return out


func _toggle_menu() -> void:
	if bool(host.get("cheat_open")):
		host.call("_toggle_cheat_panel")
		return
	var menu: Control = host.get("touch_menu")
	if menu != null:
		menu.visible = not menu.visible


# --------------------------------------------------------------------------------------------------------------- pointer

func _point(delta: float) -> void:
	var close_now := right.is_button_pressed("b")
	if close_now and not close_was:
		if bool(host.get("cheat_open")):
			host.call("_toggle_cheat_panel")
		else:
			_toggle_menu()
	close_was = close_now

	var uv := Vector2(-1, -1)
	if right.get_has_tracking_data():
		uv = screen.intersects_ray(right.global_position, -right.global_transform.basis.z)
	if uv.x < 0.0:
		dot.visible = false
		if click_was:
			_click(false)
		return
	var at := uv * Vector2(view.size)
	if at.distance_to(pointer) > 0.5:
		var motion := InputEventMouseMotion.new()
		motion.position = at
		motion.global_position = at
		motion.relative = at - pointer
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT if click_was else 0
		view.push_input(motion, true)
		pointer = at
	dot.position = at
	dot.visible = true
	var click_now := right.get_float("trigger") > PRESS
	if click_now != click_was:
		_click(click_now)

	scroll_wait -= delta
	var push := right.get_vector2("stick").y
	if absf(push) > 0.5 and scroll_wait <= 0.0:
		scroll_wait = 0.1
		for pressed in [true, false]:
			var wheel := InputEventMouseButton.new()
			wheel.button_index = MOUSE_BUTTON_WHEEL_UP if push > 0.0 else MOUSE_BUTTON_WHEEL_DOWN
			wheel.position = at
			wheel.global_position = at
			wheel.pressed = pressed
			view.push_input(wheel, true)


func _click(pressed: bool) -> void:
	click_was = pressed
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.position = pointer
	event.global_position = pointer
	event.pressed = pressed
	view.push_input(event, true)
