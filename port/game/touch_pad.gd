extends Control
## The PS1 pad on the touch screen: a stick (a ring and a knob that follows the thumb) on the left, the four face buttons on
## the right, a smaller camera stick beside them (only while the camera is turned on in F1 > Controls; a double tap on it puts
## the view back), L1/R1 in the side margins (the game's 4:3 picture leaves them free on a wide phone), GEAR above R1 (L2 and
## R2 together: what boards and leaves the gears, about all the game asks of them), Select/Start side by side at the top centre. The game reads the directions as buttons, so the stick gives up / down / left / right (two at once on a diagonal). It draws itself and answers the touches
## itself (every finger tracked on its own: two thumbs and a third finger on a shoulder button work together); main.gd
## reads `take()` once per game step, as it reads the keyboard and the gamepads, so the game cannot tell it from a pad.
##
## args.txt (Android):  touch=auto|1|0   touch_alpha=<0.05..1>   touch_size=<0.5..1.6>   touch_haptic=<ms, 0 = none>
##                      touch_safe=1 (keep clear of the screen's cut-outs, equally on both sides)
## auto (the default): shown while no gamepad is connected, hidden as soon as one is (the virtual ones some phones
## list all the time do not count). The touch menu's entry
## "Touch controls" cycles Auto / On / Off and keeps the choice (touch.txt in the XenogearsHD folder).

## The pad's bit numbers, main.gd's PAD (name -> bit).
var bits: Dictionary = {}
## main.gd, for cheat_open (the F1 panel is a touch interface of its own: the pad steps aside).
var host: Node
var mode := "auto"
var alpha := 0.4
var scale_factor := 1.0
var haptic_ms := 12
## Keep clear of the screen's cut-outs and rounded corners (Android's safe area), the same on both sides. Off by default: the
## controls then sit the same small distance from both edges.
var use_safe_area := false

## Buttons held now, and buttons pressed and let go between two game steps (a short tap must not be lost).
var held := 0
var latch := 0

## finger index -> {"kind": "dpad" | "button", "names": [String]}
var fingers := {}

## The camera stick: its ring, the knob's offset, whether it is shown, and when it was last touched (double tap).
var view_center := Vector2.ZERO
var view_radius := 50.0
var view_stick := Vector2.ZERO
var view_shown := false
var view_tap_msec := -1000

# Geometry (_layout).
var dpad_center := Vector2.ZERO
var dpad_radius := 100.0
var face := {}   # name -> [center, radius]
var boxes := {}  # name -> Rect2
var font_size := 20
## The knob's offset from the ring's centre while a thumb is on the stick.
var stick := Vector2.ZERO
var _full := false
## L1 and R1 shown (main.gd hides them where the camera stick does their work).
var shoulders := true:
	set(value):
		if value == shoulders:
			return
		shoulders = value
		if not value:
			for index in fingers.keys():
				if "l1" in fingers[index]["names"] or "r1" in fingers[index]["names"]:
					fingers.erase(index)
		_changed()
## The window's size as the layout was made for it (the control's own size is not used: under a CanvasLayer it stays 0).
var view := Vector2.ZERO

## One button on the screen for several of the pad's.
const COMBINED := {"gear": ["l2", "r2"]}

const FACE_COLORS := {
	"triangle": Color(0.35, 0.85, 0.65), "circle": Color(0.95, 0.4, 0.4),
	"cross": Color(0.45, 0.65, 1.0), "square": Color(0.95, 0.55, 0.85),
}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layout()
	visible = _wanted()


## The next game step's buttons: what is held, plus what was tapped since the last step.
func take() -> int:
	var out := held | latch
	latch = 0
	return out


## The camera stick's push, -1..1 on each axis (x right, y down), as a gamepad's right stick gives it.
func view_push() -> Vector2:
	if not (visible and view_shown):
		return Vector2.ZERO
	return (view_stick / view_radius).limit_length(1.0)


func _camera_on() -> bool:
	return host != null and bool(host.get("mouse_camera")) and bool(host.get("bridge_view"))


func cycle_mode() -> String:
	mode = {"auto": "on", "on": "off", "off": "auto"}.get(mode, "auto")
	return mode


func mode_label() -> String:
	return {"auto": "Auto", "on": "On", "off": "Off"}.get(mode, "Auto")


func _wanted() -> bool:
	if host != null and host.get("cheat_open"):
		return false
	return in_use()


## Whether the player plays by touch (true too while the F1 panel hides the pad for a moment).
func in_use() -> bool:
	match mode:
		"on":
			return true
		"off":
			return false
	return not _real_gamepad()


## A gamepad that is really there. Some phones list a virtual one at all times (Xiaomi's "uinput-xiaomi", for its own game
## features): it would hide the touch pad for good, so the devices whose name says "uinput" or "virtual" do not count.
func _real_gamepad() -> bool:
	for device in Input.get_connected_joypads():
		var joy_name := Input.get_joy_name(device).to_lower()
		if not ("uinput" in joy_name or "virtual" in joy_name):
			return true
	return false


func _process(_delta: float) -> void:
	if get_viewport_rect().size != view:
		_layout()
	var camera := _camera_on()
	if camera != view_shown:
		view_shown = camera
		if not camera:
			for index in fingers.keys():
				if fingers[index]["kind"] == "view":
					fingers.erase(index)
			view_stick = Vector2.ZERO
		queue_redraw()
	var want := _wanted()
	if want != visible:
		visible = want
		if not want:
			fingers.clear()
			held = 0
			latch = 0
			stick = Vector2.ZERO
			view_stick = Vector2.ZERO
		queue_redraw()


## Where a picture `high` window heights tall fits at the top left, above L1 or, without it, above the stick: its left and
## top in window heights and its size against the one asked for (larger only without L1, and little).
func free_corner(high: float) -> Vector3:
	if view.y <= 0.0 or not boxes.has("l1"):
		return Vector3.ZERO
	var l1: Rect2 = boxes["l1"]
	var top := 0.02
	var below := l1.position.y if shoulders else dpad_center.y - dpad_radius
	var room := below / view.y - 0.02 - top
	return Vector3(l1.position.x / view.y, top, clampf(room / high, 0.4, 1.0 if shoulders else 1.15))


# ---------------------------------------------------------------------------------------------------------- geometry

func _layout() -> void:
	view = get_viewport_rect().size
	var w := view.x
	var h := view.y
	if w <= 0.0 or h <= 0.0:
		return
	var unit := h * scale_factor
	var inset_left := 0.0
	var inset_right := 0.0
	if use_safe_area and OS.has_feature("android"):
		# The camera's cut-out and the rounded corners: the safe area, in the window's pixels; the larger side's inset
		# on both sides so the two thumbs' controls stay symmetrical.
		var safe := DisplayServer.get_display_safe_area()
		if safe.size.x > 0:
			var inset := maxf(maxf(0.0, float(safe.position.x)), maxf(0.0, w - float(safe.position.x + safe.size.x)))
			inset_left = inset
			inset_right = inset
	var side := 0.04 * h
	var floor_gap := 0.05 * h
	var left := inset_left + side
	var right := w - inset_right - side

	dpad_radius = 0.2 * unit
	dpad_center = Vector2(left + dpad_radius, h - floor_gap - dpad_radius)

	var face_radius := 0.075 * unit
	var face_offset := 0.125 * unit
	var face_center := Vector2(right - 0.2 * unit, h - floor_gap - 0.2 * unit)
	face = {
		"triangle": [face_center + Vector2(0, -face_offset), face_radius],
		"circle": [face_center + Vector2(face_offset, 0), face_radius],
		"cross": [face_center + Vector2(0, face_offset), face_radius],
		"square": [face_center + Vector2(-face_offset, 0), face_radius],
	}

	# The camera stick: low, inward of the face buttons, clear of Square and Cross.
	view_radius = 0.09 * unit
	view_center = Vector2(face_center.x - 0.25 * unit, h - floor_gap - view_radius)

	# Shoulders above the pads, Select / Start above them: all in the side margins.
	var box_w := 0.2 * unit
	var box_h := 0.09 * unit
	var top := dpad_center.y - dpad_radius
	var l1_y := top - 0.05 * h - box_h
	var l2_y := l1_y - 0.02 * h - box_h
	var small_w := 0.2 * unit
	var small_h := 0.06 * unit
	var small_gap := 0.04 * unit
	var small_y := 0.03 * h
	boxes = {
		"l1": Rect2(left, l1_y, box_w, box_h),
		"r1": Rect2(right - box_w, l1_y, box_w, box_h), "gear": Rect2(right - box_w, l2_y, box_w, box_h),
		"select": Rect2(w * 0.5 - small_gap * 0.5 - small_w, small_y, small_w, small_h),
		"start": Rect2(w * 0.5 + small_gap * 0.5, small_y, small_w, small_h),
	}
	font_size = maxi(12, int(0.04 * unit))
	queue_redraw()


# ------------------------------------------------------------------------------------------------------------ touches

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if _press(event.index, event.position):
				get_viewport().set_input_as_handled()
		elif fingers.has(event.index):
			fingers.erase(event.index)
			_changed()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and fingers.has(event.index):
		_drag(event.index, event.position)
		get_viewport().set_input_as_handled()


func _press(index: int, at: Vector2) -> bool:
	# The d-pad's touch area is a little wider than its drawing; the finger then stays with the d-pad wherever it slides.
	if at.distance_to(dpad_center) <= dpad_radius * 1.35:
		fingers[index] = _stick_finger(at)
		_changed()
		return true
	var name := _button_at(at)
	if name.is_empty():
		# The buttons come first: the camera stick takes what is near it and on none of them.
		if view_shown and at.distance_to(view_center) <= view_radius * 1.35:
			var now := Time.get_ticks_msec()
			if now - view_tap_msec < 300:
				host.set("view_reset", true)
			view_tap_msec = now
			fingers[index] = {"kind": "view", "offset": at - view_center, "names": []}
			_changed()
			return true
		return false
	fingers[index] = {"kind": "button", "names": [name]}
	_changed()
	return true


func _drag(index: int, at: Vector2) -> void:
	if fingers[index]["kind"] == "dpad":
		fingers[index] = _stick_finger(at)
	elif fingers[index]["kind"] == "view":
		fingers[index]["offset"] = at - view_center
	else:
		# A finger slides from one button to the next (a thumb rolling over the face buttons).
		var name := _button_at(at)
		fingers[index]["names"] = [] if name.is_empty() else [name]
	_changed()


## A finger on the stick: its offset from the ring's centre and the directions that makes.
func _stick_finger(at: Vector2) -> Dictionary:
	var offset := at - dpad_center
	return {"kind": "dpad", "offset": offset, "names": _directions(offset)}


## Up / down / left / right (two at once on a diagonal) for a thumb `offset` away from the ring's centre.
func _directions(offset: Vector2) -> Array:
	var length := offset.length()
	# Dead until the knob is half way along its travel.
	if length < _travel() * 0.5:
		return []
	var out := []
	if absf(offset.x) > length * 0.38:
		out.append("right" if offset.x > 0.0 else "left")
	if absf(offset.y) > length * 0.38:
		out.append("down" if offset.y > 0.0 else "up")
	return out


## How far the knob goes from the ring's centre before it meets the ring.
func _travel() -> float:
	return dpad_radius * (1.0 - 0.38 * 1.05)  # the knob (_draw) is 0.38 of the ring


## The knob held against the ring (main.gd runs then); once there, it may slip back a little.
func stick_full() -> bool:
	_full = visible and stick.length() >= _travel() * (0.9 if _full else 0.98)
	return _full


## The face button, shoulder or small button under `at` ("" for none); the areas a little larger than the drawings.
func _button_at(at: Vector2) -> String:
	var best := ""
	var best_distance := INF
	for name in face:
		var distance := at.distance_to(face[name][0])
		if distance <= face[name][1] * 1.35 and distance < best_distance:
			best = name
			best_distance = distance
	if not best.is_empty():
		return best
	for name in boxes:
		if not shoulders and name in ["l1", "r1"]:
			continue
		if (boxes[name] as Rect2).grow(0.012 * view.y).has_point(at):
			return name
	return ""


func _changed() -> void:
	var now := 0
	stick = Vector2.ZERO
	view_stick = Vector2.ZERO
	for index in fingers:
		if fingers[index]["kind"] == "view":
			view_stick = fingers[index]["offset"]
		if fingers[index]["kind"] == "dpad":
			stick = fingers[index]["offset"]
		for name in fingers[index]["names"]:
			for each in COMBINED.get(name, [name]):
				if bits.has(each):
					now |= 1 << bits[each]
	var pressed := now & ~held
	if pressed != 0:
		latch |= pressed
		if haptic_ms > 0 and OS.has_feature("android"):
			Input.vibrate_handheld(haptic_ms)
	held = now
	queue_redraw()


func _is_down(name: String) -> bool:
	for each in COMBINED.get(name, [name]):
		if not bits.has(each) or (held & (1 << bits[each])) == 0:
			return false
	return true


# ------------------------------------------------------------------------------------------------------------ drawing

func _draw() -> void:
	if not visible:
		return
	var line := Color(1, 1, 1, alpha)
	var fill := Color(1, 1, 1, minf(1.0, alpha * 1.7))
	var width := maxf(2.0, view.y * 0.004)

	# Stick: a ring, and a knob that follows the thumb (it stays inside the ring).
	var knob_radius := dpad_radius * 0.38
	var knob := dpad_center + stick.limit_length(dpad_radius - knob_radius * 1.05)
	var active := stick != Vector2.ZERO
	draw_arc(dpad_center, dpad_radius, 0.0, TAU, 64, line, width, true)
	draw_circle(knob, knob_radius, Color(1, 1, 1, minf(1.0, alpha * (1.8 if active else 1.0))))
	draw_arc(knob, knob_radius, 0.0, TAU, 40, Color(1, 1, 1, minf(1.0, alpha * 2.0)), width, true)

	if view_shown:
		var view_knob_radius := view_radius * 0.42
		var view_knob := view_center + view_stick.limit_length(view_radius - view_knob_radius * 1.05)
		draw_arc(view_center, view_radius, 0.0, TAU, 48, line, width, true)
		draw_circle(view_knob, view_knob_radius, Color(1, 1, 1, minf(1.0, alpha * (1.8 if view_stick != Vector2.ZERO else 1.0))))
		draw_arc(view_knob, view_knob_radius, 0.0, TAU, 32, Color(1, 1, 1, minf(1.0, alpha * 2.0)), width, true)

	# Face buttons: a ring and the PlayStation's symbol, in its colour.
	for name in face:
		var centre: Vector2 = face[name][0]
		var radius: float = face[name][1]
		var colour: Color = FACE_COLORS[name]
		colour.a = minf(1.0, alpha * 2.0)
		if _is_down(name):
			draw_circle(centre, radius, Color(colour.r, colour.g, colour.b, minf(1.0, alpha * 1.5)))
		draw_arc(centre, radius, 0.0, TAU, 40, line, width, true)
		_symbol(name, centre, radius * 0.45, colour, width * 1.3)

	# Shoulders and Select / Start.
	var font := ThemeDB.fallback_font
	var labels := {"l1": "L1", "r1": "R1", "gear": "GEAR", "select": "SELECT", "start": "START"}
	for name in boxes:
		if not shoulders and name in ["l1", "r1"]:
			continue
		var box: Rect2 = boxes[name]
		if _is_down(name):
			draw_rect(box, fill)
		draw_rect(box, line, false, width)
		var baseline := box.position + Vector2(0.0, box.size.y * 0.5 + font_size * 0.35)
		draw_string(font, baseline, labels[name], HORIZONTAL_ALIGNMENT_CENTER, box.size.x, font_size, Color(1, 1, 1, minf(1.0, alpha * 2.0)))


func _symbol(name: String, centre: Vector2, radius: float, colour: Color, width: float) -> void:
	match name:
		"circle":
			draw_arc(centre, radius, 0.0, TAU, 32, colour, width, true)
		"cross":
			draw_line(centre + Vector2(-radius, -radius), centre + Vector2(radius, radius), colour, width, true)
			draw_line(centre + Vector2(-radius, radius), centre + Vector2(radius, -radius), colour, width, true)
		"square":
			draw_rect(Rect2(centre - Vector2(radius, radius), Vector2(radius, radius) * 2.0), colour, false, width)
		"triangle":
			var top := centre + Vector2(0, -radius * 1.05)
			var right := centre + Vector2(radius * 1.0, radius * 0.75)
			var left := centre + Vector2(-radius * 1.0, radius * 0.75)
			draw_polyline(PackedVector2Array([top, right, left, top]), colour, width, true)
