class_name RacerInput
extends RefCounted

## Unified control input for Land, Air, and Sea vehicles across Keyboard, Gamepad, and Mobile Touch.

var throttle: float = 0.0   # -1.0 (reverse/brake) .. 1.0 (accelerate)
var steer: float = 0.0      # -1.0 (left) .. 1.0 (right)
var drift: bool = false
var use_item: bool = false
var barrel_roll: bool = false
var respawn: bool = false

# Mobile touch overlay writes cleanly into independent flags (no stuck steering when switching thumbs!)
static var touch_left: bool = false
static var touch_right: bool = false
static var touch_gas: bool = false
static var touch_brake: bool = false
static var touch_drift: bool = false
static var touch_use_item: bool = false
static var touch_roll: bool = false


static func reset_touch() -> void:
	touch_left = false
	touch_right = false
	touch_gas = false
	touch_brake = false
	touch_drift = false
	touch_use_item = false
	touch_roll = false


static func from_player() -> RacerInput:
	var inp := RacerInput.new()
	var accel := 0.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP) or touch_gas:
		accel += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN) or touch_brake:
		accel -= 1.0

	var turn := 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT) or touch_left:
		turn -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT) or touch_right:
		turn += 1.0

	if Input.get_connected_joypads().size() > 0:
		var joy_x := Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
		if absf(joy_x) > 0.15:
			turn = clampf(turn + joy_x, -1.0, 1.0)
		var rt := Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT)
		var lt := Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT)
		if rt > 0.1 or lt > 0.1:
			accel = clampf(accel + rt - lt, -1.0, 1.0)

	inp.throttle = clampf(accel, -1.0, 1.0)
	inp.steer = clampf(turn, -1.0, 1.0)
	inp.drift = (
		Input.is_key_pressed(KEY_SPACE)
		or Input.is_key_pressed(KEY_SHIFT)
		or (Input.get_connected_joypads().size() > 0 and Input.is_joy_button_pressed(0, JOY_BUTTON_B))
		or touch_drift
	)
	inp.use_item = (
		Input.is_key_pressed(KEY_E)
		or Input.is_key_pressed(KEY_F)
		or Input.is_key_pressed(KEY_CTRL)
		or Input.is_key_pressed(KEY_ENTER)
		or (Input.get_connected_joypads().size() > 0 and (Input.is_joy_button_pressed(0, JOY_BUTTON_A) or Input.is_joy_button_pressed(0, JOY_BUTTON_X)))
		or touch_use_item
	)
	inp.barrel_roll = (
		Input.is_key_pressed(KEY_Q)
		or Input.is_key_pressed(KEY_Z)
		or Input.is_key_pressed(KEY_C)
		or touch_roll
	)
	inp.respawn = Input.is_key_pressed(KEY_R)
	return inp
