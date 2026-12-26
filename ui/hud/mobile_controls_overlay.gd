class_name MobileControlsOverlay
extends CanvasLayer

## Reusable Mobile Touch Controls overlay shared by Air, Sea, and Mixed Race scenes.
## Auto-shown on touchscreens; toggle with [M] on PC to preview & test.
## Includes: Left/Right steering, Gas, Brake, Drift, Item, 360 Roll, and Menu button!

var _panel: Control


func _ready() -> void:
	layer = 5
	_panel = Control.new()
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = DisplayServer.is_touchscreen_available()
	add_child(_panel)

	# Left thumb: steering
	var btn_l := _make_btn("<", Vector2(28, -140), Vector2(104, 104), Control.PRESET_BOTTOM_LEFT)
	var btn_r := _make_btn(">", Vector2(146, -140), Vector2(104, 104), Control.PRESET_BOTTOM_LEFT)
	btn_l.button_down.connect(func(): RacerInput.touch_left = true)
	btn_l.button_up.connect(func(): RacerInput.touch_left = false)
	btn_r.button_down.connect(func(): RacerInput.touch_right = true)
	btn_r.button_up.connect(func(): RacerInput.touch_right = false)

	# Right thumb: Gas, Brake, Drift, Item, 360° Roll
	var btn_gas := _make_btn("GAS", Vector2(-132, -238), Vector2(104, 100), Control.PRESET_BOTTOM_RIGHT)
	var btn_brk := _make_btn("BRK", Vector2(-248, -140), Vector2(100, 92), Control.PRESET_BOTTOM_RIGHT)
	var btn_drift := _make_btn("DRIFT", Vector2(-248, -244), Vector2(100, 92), Control.PRESET_BOTTOM_RIGHT)
	var btn_item := _make_btn("ITEM", Vector2(-132, -348), Vector2(104, 92), Control.PRESET_BOTTOM_RIGHT)
	var btn_roll := _make_btn("360°", Vector2(-248, -348), Vector2(100, 92), Control.PRESET_BOTTOM_RIGHT)

	btn_gas.button_down.connect(func(): RacerInput.touch_gas = true)
	btn_gas.button_up.connect(func(): RacerInput.touch_gas = false)
	btn_brk.button_down.connect(func(): RacerInput.touch_brake = true)
	btn_brk.button_up.connect(func(): RacerInput.touch_brake = false)
	btn_drift.button_down.connect(func(): RacerInput.touch_drift = true)
	btn_drift.button_up.connect(func(): RacerInput.touch_drift = false)
	btn_item.button_down.connect(func(): RacerInput.touch_use_item = true)
	btn_item.button_up.connect(func(): RacerInput.touch_use_item = false)
	btn_roll.button_down.connect(func(): RacerInput.touch_roll = true)
	btn_roll.button_up.connect(func(): RacerInput.touch_roll = false)

	for b in [btn_l, btn_r, btn_gas, btn_brk, btn_drift, btn_item, btn_roll]:
		_panel.add_child(b)

	# Always-visible compact MENU button (top-right corner) for mobile users without ESC key
	var menu_btn := Button.new()
	menu_btn.text = "MENU"
	menu_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	menu_btn.offset_left = -102
	menu_btn.offset_right = -16
	menu_btn.offset_top = 16
	menu_btn.offset_bottom = 56
	menu_btn.pressed.connect(func():
		RacerInput.reset_touch()
		get_tree().change_scene_to_file("res://ui/menus/main_menu.tscn")
	)
	add_child(menu_btn)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_M:
		if _panel:
			_panel.visible = not _panel.visible


func _exit_tree() -> void:
	RacerInput.reset_touch()


func _make_btn(label: String, offset: Vector2, sz: Vector2, preset: int) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.set_anchors_preset(preset)
	btn.offset_left = offset.x
	btn.offset_top = offset.y
	btn.offset_right = offset.x + sz.x
	btn.offset_bottom = offset.y + sz.y
	btn.modulate = Color(1, 1, 1, 0.80)
	return btn
