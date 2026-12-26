class_name RaceHUD
extends CanvasLayer

## Translucent glass-styled arcade HUD (following design-glass-game-hud):
## - Legible over bright desert sand AND dark crystal tunnel via tinted glass panels + crisp borders
## - Position, Lap, Timer, Speedometer, Drift/Boost charge bar, Live Track Minimap
## - Dedicated Mobile Touch Controls (auto on touch devices or toggle with M on PC)

class MinimapControl extends Control:
	var track_ref: TrackBase
	var racers_ref: Array = []
	var _bounds_min := Vector2(-200, -170)
	var _bounds_max := Vector2(200, 170)

	func configure(t: TrackBase, r_list: Array) -> void:
		track_ref = t
		racers_ref = r_list
		if track_ref != null and not track_ref.waypoints.is_empty():
			var mn := Vector2(INF, INF)
			var mx := Vector2(-INF, -INF)
			for p in track_ref.waypoints:
				mn.x = minf(mn.x, p.x)
				mn.y = minf(mn.y, p.z)
				mx.x = maxf(mx.x, p.x)
				mx.y = maxf(mx.y, p.z)
			_bounds_min = mn - Vector2(22, 22)
			_bounds_max = mx + Vector2(22, 22)

	func _to_map(world_p: Vector3) -> Vector2:
		var span := _bounds_max - _bounds_min
		var nx := (world_p.x - _bounds_min.x) / maxf(1.0, span.x)
		var ny := (world_p.z - _bounds_min.y) / maxf(1.0, span.y)
		return Vector2(nx * size.x, ny * size.y)

	func _draw() -> void:
		if track_ref == null or track_ref.waypoints.size() < 3:
			return
		# Draw shortcuts in glowing green
		for key in track_ref.shortcuts.keys():
			var sc_pts: Array = track_ref.shortcuts[key]
			if sc_pts.size() >= 2:
				var line := PackedVector2Array()
				for p in sc_pts:
					line.append(_to_map(p))
				draw_polyline(line, Color(0.28, 0.92, 0.48, 0.85), 2.5, true)

		# Draw main closed circuit
		var main_line := PackedVector2Array()
		for p in track_ref.waypoints:
			main_line.append(_to_map(p))
		main_line.append(_to_map(track_ref.waypoints[0]))
		draw_polyline(main_line, Color(0.95, 0.96, 1.0, 0.78), 4.0, true)

		# Draw racers (AI first, Player on top with gold ring!)
		var ai_colors := [Color(0.25, 0.62, 1.0), Color(1.0, 0.82, 0.2), Color(0.28, 0.9, 0.45)]
		var ai_i := 0
		for r in racers_ref:
			if r.vehicle == null or r.is_player:
				continue
			var mp := _to_map(r.vehicle.global_position)
			draw_circle(mp, 4.5, ai_colors[ai_i % ai_colors.size()])
			ai_i += 1
		for r in racers_ref:
			if r.vehicle != null and r.is_player:
				var mp := _to_map(r.vehicle.global_position)
				draw_circle(mp, 7.0, Color(1.0, 0.92, 0.25))
				draw_circle(mp, 4.5, Color(0.95, 0.18, 0.2))

class SpeedLinesControl extends Control:
	var intensity: float = 0.0  # 0..1 drawn cleanly around viewport edges at high speed/boost

	func _draw() -> void:
		if intensity <= 0.05:
			return
		var center := size * 0.5
		var r_inner := minf(size.x, size.y) * 0.38
		var r_outer := size.length() * 0.6
		var phase := float(Time.get_ticks_msec()) * 0.015
		var count := 18
		for i in range(count):
			var ang := (float(i) / float(count)) * TAU + sin(phase + i * 2.1) * 0.04
			var pulse := 0.55 + 0.45 * sin(phase * 2.0 + float(i) * 1.7)
			var dir := Vector2(cos(ang), sin(ang))
			var p0 := center + dir * (r_inner + (1.0 - pulse) * 55.0)
			var p1 := center + dir * r_outer
			var col := Color(1.0, 1.0, 1.0, intensity * 0.36 * pulse)
			draw_line(p0, p1, col, 2.2)

var race_manager: RaceManager
var _pos_label: Label
var _speed_lines: SpeedLinesControl
var _motion_blur_rect: ColorRect
var _lap_label: Label
var _speed_label: Label
var _time_label: Label
var _boost_bar: ProgressBar
var _boost_title: Label
var _item_panel: PanelContainer
var _item_label: Label
var _item_hint: Label
var _center_label: Label
var _wrong_way_label: Label
var _toast_label: Label
var _results_panel: PanelContainer
var _results_body: Label
var _mobile_layer: Control
var _minimap: MinimapControl
var _center_fade: float = 0.0
var _toast_fade: float = 0.0


func _ready() -> void:
	_build_ui()


func bind(manager: RaceManager) -> void:
	race_manager = manager
	if not manager.countdown_tick.is_connected(_on_countdown_tick):
		manager.countdown_tick.connect(_on_countdown_tick)
	if not manager.player_toast.is_connected(_on_player_toast):
		manager.player_toast.connect(_on_player_toast)
	if not manager.race_finished.is_connected(_on_race_finished):
		manager.race_finished.connect(_on_race_finished)
	if not manager.player_item_changed.is_connected(_on_player_item_changed):
		manager.player_item_changed.connect(_on_player_item_changed)
	if _results_panel:
		_results_panel.visible = false
	if _minimap and manager.track != null:
		_minimap.configure(manager.track, manager.racers)


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Full-screen radial speed Motion Blur (zero blur at low speed, crisp fast edges on Nitro!)
	var mb_shader := load("res://assets/shaders/motion_blur.gdshader") as Shader
	if mb_shader != null:
		_motion_blur_rect = ColorRect.new()
		_motion_blur_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_motion_blur_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mb_mat := ShaderMaterial.new()
		mb_mat.shader = mb_shader
		mb_mat.set_shader_parameter("blur_strength", 0.0)
		_motion_blur_rect.material = mb_mat
		root.add_child(_motion_blur_rect)

	# Radial arcade speed lines (visible at high speed & nitro boost)
	_speed_lines = SpeedLinesControl.new()
	_speed_lines.set_anchors_preset(Control.PRESET_FULL_RECT)
	_speed_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_speed_lines)

	# Top-left glass card: Position + Lap
	var tl_panel := _make_glass_card()
	tl_panel.position = Vector2(20, 20)
	root.add_child(tl_panel)
	var tl_box := VBoxContainer.new()
	tl_panel.add_child(tl_box)
	_pos_label = _make_label("1st / 4", 36, Color(1.0, 0.88, 0.28))
	_lap_label = _make_label("LAP 1 / 3", 20, Color(0.96, 0.97, 1.0))
	tl_box.add_child(_pos_label)
	tl_box.add_child(_lap_label)

	# Top-center-left glass card: Active Weapon / Power-Up Slot
	_item_panel = _make_glass_card()
	_item_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_item_panel.offset_left = -82
	_item_panel.offset_right = 82
	_item_panel.offset_top = 18
	_item_panel.offset_bottom = 94
	root.add_child(_item_panel)
	var item_box := VBoxContainer.new()
	item_box.add_theme_constant_override("separation", 2)
	_item_panel.add_child(item_box)
	_item_label = _make_label("EMPTY", 22, Color(0.65, 0.72, 0.82))
	_item_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_item_hint = _make_label("[E] ITEM", 12, Color(0.85, 0.90, 1.0, 0.85))
	_item_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item_box.add_child(_item_label)
	item_box.add_child(_item_hint)

	# Top-right glass card: Track + Timer + Live Minimap
	var tr_panel := _make_glass_card()
	tr_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr_panel.offset_left = -225
	tr_panel.offset_right = -20
	tr_panel.offset_top = 20
	tr_panel.offset_bottom = 250
	root.add_child(tr_panel)
	var tr_box := VBoxContainer.new()
	tr_box.add_theme_constant_override("separation", 6)
	tr_panel.add_child(tr_box)
	var track_lbl := _make_label("SAND VALLEY", 15, Color(0.42, 0.92, 1.0))
	track_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_time_label = _make_label("00:00.0", 24, Color(1, 1, 1))
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tr_box.add_child(track_lbl)
	tr_box.add_child(_time_label)

	_minimap = MinimapControl.new()
	_minimap.custom_minimum_size = Vector2(175, 138)
	tr_box.add_child(_minimap)

	# Bottom-right glass card: Speedometer + Drift/Boost Gauge
	var br_panel := _make_glass_card()
	br_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	br_panel.offset_left = -240
	br_panel.offset_right = -20
	br_panel.offset_top = -126
	br_panel.offset_bottom = -20
	root.add_child(br_panel)
	var br_box := VBoxContainer.new()
	br_box.add_theme_constant_override("separation", 6)
	br_panel.add_child(br_box)
	_speed_label = _make_label("0 KM/H", 30, Color(1.0, 0.72, 0.24))
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boost_title = _make_label("DRIFT / NITRO", 12, Color(0.55, 0.92, 1.0))
	_boost_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boost_bar = ProgressBar.new()
	_boost_bar.min_value = 0.0
	_boost_bar.max_value = 100.0
	_boost_bar.show_percentage = false
	_boost_bar.custom_minimum_size = Vector2(180, 14)
	br_box.add_child(_speed_label)
	br_box.add_child(_boost_title)
	br_box.add_child(_boost_bar)

	# Bottom-left PC hint
	var hint := _make_label("WASD/Arrows: Drive  |  SPACE: Drift  |  E: Use Item  |  R: Back to Track  |  M: Mobile UI", 14, Color(0.95, 0.97, 1.0, 0.9))
	hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint.offset_left = 20
	hint.offset_top = -36
	hint.offset_right = 680
	hint.offset_bottom = -12
	root.add_child(hint)

	# Center countdown
	_center_label = _make_label("", 88, Color(1.0, 0.92, 0.25))
	_center_label.set_anchors_preset(Control.PRESET_CENTER)
	_center_label.offset_left = -260
	_center_label.offset_right = 260
	_center_label.offset_top = -90
	_center_label.offset_bottom = 50
	_center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	root.add_child(_center_label)

	# Bold flashing WRONG WAY alert banner
	_wrong_way_label = _make_label("WRONG WAY!  TURN AROUND", 44, Color(1.0, 0.22, 0.18))
	_wrong_way_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_wrong_way_label.offset_left = -360
	_wrong_way_label.offset_right = 360
	_wrong_way_label.offset_top = 152
	_wrong_way_label.offset_bottom = 220
	_wrong_way_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wrong_way_label.visible = false
	root.add_child(_wrong_way_label)

	# Top-center toast
	_toast_label = _make_label("", 34, Color(0.35, 0.95, 1.0))
	_toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_label.offset_left = -280
	_toast_label.offset_right = 280
	_toast_label.offset_top = 86
	_toast_label.offset_bottom = 146
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_toast_label)

	# Finish Results Panel
	_results_panel = _make_glass_card()
	_results_panel.set_anchors_preset(Control.PRESET_CENTER)
	_results_panel.offset_left = -220
	_results_panel.offset_right = 220
	_results_panel.offset_top = -170
	_results_panel.offset_bottom = 170
	_results_panel.visible = false
	root.add_child(_results_panel)

	var res_box := VBoxContainer.new()
	res_box.add_theme_constant_override("separation", 14)
	_results_panel.add_child(res_box)
	var res_title := _make_label("RACE COMPLETE!", 32, Color(1.0, 0.86, 0.22))
	res_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	res_box.add_child(res_title)
	_results_body = _make_label("", 22, Color(0.96, 0.97, 1.0))
	_results_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	res_box.add_child(_results_body)

	var restart_btn := Button.new()
	restart_btn.text = "RACE AGAIN"
	restart_btn.custom_minimum_size = Vector2(200, 48)
	restart_btn.pressed.connect(func():
		if race_manager:
			_results_panel.visible = false
			race_manager.restart_race()
	)
	res_box.add_child(restart_btn)

	_build_mobile_controls(root)


func _build_mobile_controls(parent: Control) -> void:
	_mobile_layer = Control.new()
	_mobile_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mobile_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mobile_layer.visible = DisplayServer.is_touchscreen_available()
	parent.add_child(_mobile_layer)

	var btn_left := _make_touch_btn("<", Vector2(28, -148), Vector2(105, 105), Control.PRESET_BOTTOM_LEFT)
	var btn_right := _make_touch_btn(">", Vector2(148, -148), Vector2(105, 105), Control.PRESET_BOTTOM_LEFT)
	btn_left.button_down.connect(func(): RacerInput.touch_left = true)
	btn_left.button_up.connect(func(): RacerInput.touch_left = false)
	btn_right.button_down.connect(func(): RacerInput.touch_right = true)
	btn_right.button_up.connect(func(): RacerInput.touch_right = false)

	var btn_gas := _make_touch_btn("GAS", Vector2(-132, -250), Vector2(105, 105), Control.PRESET_BOTTOM_RIGHT)
	var btn_brk := _make_touch_btn("BRK", Vector2(-252, -138), Vector2(105, 92), Control.PRESET_BOTTOM_RIGHT)
	var btn_drift := _make_touch_btn("DRIFT", Vector2(-252, -250), Vector2(105, 105), Control.PRESET_BOTTOM_RIGHT)
	var btn_item := _make_touch_btn("ITEM", Vector2(-132, -370), Vector2(105, 92), Control.PRESET_BOTTOM_RIGHT)
	btn_gas.button_down.connect(func(): RacerInput.touch_gas = true)
	btn_gas.button_up.connect(func(): RacerInput.touch_gas = false)
	btn_brk.button_down.connect(func(): RacerInput.touch_brake = true)
	btn_brk.button_up.connect(func(): RacerInput.touch_brake = false)
	btn_drift.button_down.connect(func(): RacerInput.touch_drift = true)
	btn_drift.button_up.connect(func(): RacerInput.touch_drift = false)
	btn_item.button_down.connect(func(): RacerInput.touch_use_item = true)
	btn_item.button_up.connect(func(): RacerInput.touch_use_item = false)

	for b in [btn_left, btn_right, btn_gas, btn_brk, btn_drift, btn_item]:
		_mobile_layer.add_child(b)

	# Always-visible MENU button (top-left under position card) for mobile/touch users
	var menu_btn := Button.new()
	menu_btn.text = "MENU"
	menu_btn.position = Vector2(20, 118)
	menu_btn.custom_minimum_size = Vector2(88, 36)
	menu_btn.pressed.connect(func():
		RacerInput.reset_touch()
		get_tree().change_scene_to_file("res://ui/menus/main_menu.tscn")
	)
	parent.add_child(menu_btn)


func _make_touch_btn(label: String, offset: Vector2, sz: Vector2, preset: int) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.set_anchors_preset(preset)
	btn.offset_left = offset.x
	btn.offset_top = offset.y
	btn.offset_right = offset.x + sz.x
	btn.offset_bottom = offset.y + sz.y
	btn.modulate = Color(1, 1, 1, 0.82)
	return btn


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_M:
		if _mobile_layer:
			_mobile_layer.visible = not _mobile_layer.visible


func _process(delta: float) -> void:
	if _center_fade > 0.0:
		_center_fade -= delta
		_center_label.modulate.a = clampf(_center_fade * 1.4, 0.0, 1.0)
	if _toast_fade > 0.0:
		_toast_fade -= delta
		_toast_label.modulate.a = clampf(_toast_fade * 1.2, 0.0, 1.0)

	if race_manager == null or race_manager.player_racer == null:
		return

	var p := race_manager.player_racer
	_pos_label.text = "%s / %d" % [_ordinal(p.race_position), race_manager.racers.size()]
	_lap_label.text = "LAP %d / %d" % [mini(p.lap, race_manager.total_laps), race_manager.total_laps]

	var kmh := int(round(p.vehicle.get_speed() * 3.6))
	_speed_label.text = "%d KM/H" % kmh

	if _speed_lines:
		var spd_i := clampf((p.vehicle.get_speed_ratio() - 0.72) / 0.55, 0.0, 1.0)
		if p.vehicle.boost_timer > 0.0:
			spd_i = maxf(spd_i, 0.92)
		_speed_lines.intensity = spd_i
		_speed_lines.queue_redraw()
		if _motion_blur_rect and _motion_blur_rect.material is ShaderMaterial:
			var mb := (0.017 if p.vehicle.boost_timer > 0.0 else spd_i * 0.010)
			(_motion_blur_rect.material as ShaderMaterial).set_shader_parameter("blur_strength", mb)

	if p.vehicle.boost_timer > 0.0:
		_boost_title.text = "NITRO ACTIVE!"
		_boost_bar.value = clampf((p.vehicle.boost_timer / 1.45) * 100.0, 0.0, 100.0)
	elif p.vehicle.drift_charge > 0.02:
		if p.vehicle.drift_tier == 2:
			_boost_title.text = "SUPER TURBO!"
		elif p.vehicle.drift_tier == 1:
			_boost_title.text = "MINI TURBO!"
		else:
			_boost_title.text = "DRIFT CHARGING"
		_boost_bar.value = p.vehicle.drift_charge * 100.0
	else:
		_boost_title.text = "DRIFT / NITRO"
		_boost_bar.value = 0.0

	var mins := int(race_manager.race_time / 60.0)
	var secs := fmod(race_manager.race_time, 60.0)
	_time_label.text = "%02d:%04.1f" % [mins, secs]

	if _wrong_way_label:
		_wrong_way_label.visible = p.is_wrong_way
		if p.is_wrong_way:
			_wrong_way_label.modulate.a = 0.55 + 0.45 * absf(sin(float(Time.get_ticks_msec()) * 0.009))

	if _minimap:
		_minimap.queue_redraw()


func _on_countdown_tick(txt: String) -> void:
	_center_label.text = txt
	_center_fade = 1.15


func _on_player_toast(msg: String) -> void:
	_toast_label.text = msg
	_toast_fade = 1.6


func _on_player_item_changed(item: WeaponTypes.Item) -> void:
	if _item_label == null:
		return
	if item == WeaponTypes.Item.NONE:
		_item_label.text = "EMPTY"
		_item_label.add_theme_color_override("font_color", Color(0.65, 0.72, 0.82))
		_item_hint.text = "[E] ITEM"
	else:
		_item_label.text = WeaponTypes.get_display_name(item)
		_item_label.add_theme_color_override("font_color", WeaponTypes.get_color(item))
		_item_hint.text = "PRESS [E]!"


func _on_race_finished(ordered: Array) -> void:
	var lines: PackedStringArray = []
	for i in range(ordered.size()):
		var r: RacerController = ordered[i]
		var tag := " (YOU)" if r.is_player else ""
		lines.append("%s  %s%s" % [_ordinal(i + 1), r.racer_name, tag])
	_results_body.text = "\n".join(lines)
	_results_panel.visible = true


static func _ordinal(n: int) -> String:
	match n:
		1: return "1st"
		2: return "2nd"
		3: return "3rd"
		_: return "%dth" % n


static func _make_glass_card() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.15, 0.72)
	sb.border_color = Color(0.68, 0.86, 1.0, 0.34)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.corner_radius_top_left = 14
	sb.corner_radius_top_right = 14
	sb.corner_radius_bottom_left = 14
	sb.corner_radius_bottom_right = 14
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	p.add_theme_stylebox_override("panel", sb)
	return p


static func _make_label(txt: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.08, 0.95))
	l.add_theme_constant_override("outline_size", 4)
	return l
