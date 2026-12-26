extends Node3D

## Phase 4 Playable Sea Race Prototype — Track 03: Coral Harbor (Hydro Arcade!)
## Open sea_race_prototype.tscn in Godot and press F6 to race Boat 01: Void Wave!

var track: SeaTrack
var player_boat: SeaVehicle
var ai_boats: Array[SeaVehicle] = []
var ai_drivers: Array[SeaAIDriver] = []
var camera: Camera3D
var status_label: Label
var speed_label: Label
var toast_label: Label
var _motion_blur_rect: ColorRect
var _reflection_probe: ReflectionProbe
var _toast_fade: float = 0.0
var _smooth_fwd: Vector3 = Vector3.FORWARD
var _wave_clock: float = 0.0
var _cp_laps := {}
var _cp_idx := {}


func _ready() -> void:
	for preview_name in ["CoralHarborPreview", "VoidWavePreview", "OceanPreview"]:
		var prev := get_node_or_null(preview_name)
		if prev:
			prev.queue_free()

	_setup_sky_and_sun()

	track = SeaTrack.new()
	track.name = "CoralHarborTrack"
	add_child(track)
	track.boost_gate_hit.connect(func(v):
		if v == player_boat: _toast("BOOST GATE!")
	)
	track.ramp_launched.connect(func(v):
		if v == player_boat: _toast("WAVE JUMP!")
	)
	track.checkpoint_crossed.connect(_on_cp_crossed)

	# Player using saved Garage loadout (character + custom sea vehicle!)
	var ch := PlayerConfig.get_character()
	var sv := PlayerConfig.get_sea_vehicle()
	player_boat = SeaVehicle.new()
	player_boat.name = "Player_VoidWave"
	player_boat.model_path = sv["model_path"]
	add_child(player_boat)
	if sv["model_path"].contains("boat_01"):
		player_boat.set_body_color(sv["color"])
	var seat := player_boat.get_driver_seat()
	if seat:
		var vl := VoidLordDriver.new()
		vl.model_path = ch["model_path"]
		vl.wear_glossy_helmet = true  # Glossy helmet vs matte woven jacket!
		seat.add_child(vl)
		if ch["model_path"].contains("void_lord"):
			vl.set_tint_variant(ch["vest"])
	var pslot := track.get_start_slot(0)
	player_boat.reset_to_pose(pslot["pos"], pslot["fwd"])
	player_boat.can_drive = true
	_cp_laps[player_boat] = 1
	_cp_idx[player_boat] = 0

	# 3 AI Boats (Coral Torpedo Red, Aqua Hopper Yellow, Emerald Hydro)
	var colors := [Color(0.92, 0.18, 0.16), Color(0.96, 0.80, 0.14), Color(0.16, 0.82, 0.36)]
	for i in range(3):
		var ab := SeaVehicle.new()
		ab.name = "AI_Boat_%d" % i
		add_child(ab)
		ab.set_body_color(colors[i])
		var slot := track.get_start_slot(i + 1)
		ab.reset_to_pose(slot["pos"], slot["fwd"])
		ab.can_drive = true
		ai_boats.append(ab)
		_cp_laps[ab] = 1
		_cp_idx[ab] = 0

		var ad := SeaAIDriver.new()
		ad.setup(track, -4.5 + i * 4.5, 0.90 + i * 0.03)
		ai_drivers.append(ad)

	camera = Camera3D.new()
	camera.current = true
	camera.far = 1100.0
	camera.fov = 72.0
	add_child(camera)
	_smooth_fwd = player_boat.get_forward_dir()

	_reflection_probe = ReflectionProbe.new()
	_reflection_probe.size = Vector3(52.0, 32.0, 52.0)
	_reflection_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	add_child(_reflection_probe)

	_build_hud()
	add_child(MobileControlsOverlay.new())


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_tree().change_scene_to_file("res://ui/menus/main_menu.tscn")


func _physics_process(delta: float) -> void:
	_wave_clock += delta
	track.set_wave_time(_wave_clock)

	var inp := RacerInput.from_player()
	if inp.respawn:
		var pose := track.get_nearest_pose(player_boat.global_position)
		player_boat.reset_to_pose(pose["pos"], pose["fwd"])
	player_boat.apply_input(inp, delta)

	for i in range(ai_boats.size()):
		var ai_inp := ai_drivers[i].compute_input(ai_boats[i], delta)
		ai_boats[i].apply_input(ai_inp, delta)

	# Dynamic hydro chase camera
	var fwd := player_boat.get_forward_dir()
	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z).normalized()
	_smooth_fwd = _smooth_fwd.slerp(flat_fwd, clampf((4.8 if player_boat.is_drifting else 7.2) * delta, 0.0, 1.0)).normalized()
	var desired := player_boat.global_position - _smooth_fwd * 9.8 + Vector3(0.0, 4.2, 0.0)
	camera.global_position = camera.global_position.lerp(desired, clampf(9.0 * delta, 0.0, 1.0))
	camera.look_at(player_boat.global_position + _smooth_fwd * 5.0 + Vector3(0.0, 1.2, 0.0), Vector3.UP)
	var target_fov := 88.0 if player_boat.boost_timer > 0.0 else lerpf(70.0, 79.0, clampf(player_boat.current_speed / 42.0, 0.0, 1.0))
	camera.fov = lerpf(camera.fov, target_fov, clampf(6.5 * delta, 0.0, 1.0))

	if _reflection_probe:
		_reflection_probe.global_position = player_boat.global_position + Vector3(0.0, 2.0, 0.0)
	if _motion_blur_rect and _motion_blur_rect.material is ShaderMaterial:
		var mb := 0.017 if player_boat.boost_timer > 0.0 else clampf((player_boat.current_speed - 28.0) / 30.0, 0.0, 1.0) * 0.009
		(_motion_blur_rect.material as ShaderMaterial).set_shader_parameter("blur_strength", mb)

	if speed_label:
		speed_label.text = "%d KTS" % int(round(player_boat.current_speed * 2.1))
	if status_label:
		status_label.text = "CORAL HARBOR  |  LAP %d / %d" % [mini(_cp_laps.get(player_boat, 1), 3), 3]
	if _toast_fade > 0.0:
		_toast_fade -= delta
		toast_label.modulate.a = clampf(_toast_fade * 1.4, 0.0, 1.0)


func _on_cp_crossed(veh: SeaVehicle, idx: int) -> void:
	var cur: int = _cp_idx.get(veh, 0)
	var diff := (idx - cur + 12) % 12
	if idx == 0 and cur >= 8:
		_cp_idx[veh] = 0
		_cp_laps[veh] = int(_cp_laps.get(veh, 1)) + 1
		if veh == player_boat:
			_toast("LAP %d / 3!" % _cp_laps[veh] if _cp_laps[veh] <= 3 else "FINISH!")
	elif diff >= 1 and diff <= 3 and cur + diff < 12:
		_cp_idx[veh] = idx


func _toast(msg: String) -> void:
	if toast_label:
		toast_label.text = msg
		_toast_fade = 1.5


func _build_hud() -> void:
	var cl := CanvasLayer.new()
	add_child(cl)
	var mb_shader := load("res://assets/shaders/motion_blur.gdshader") as Shader
	if mb_shader != null:
		_motion_blur_rect = ColorRect.new()
		_motion_blur_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_motion_blur_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mm := ShaderMaterial.new()
		mm.shader = mb_shader
		_motion_blur_rect.material = mm
		cl.add_child(_motion_blur_rect)

	status_label = Label.new()
	status_label.position = Vector2(24, 20)
	status_label.add_theme_font_size_override("font_size", 26)
	status_label.add_theme_color_override("font_color", Color(0.45, 0.96, 1.0))
	cl.add_child(status_label)

	speed_label = Label.new()
	speed_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	speed_label.offset_left = -220
	speed_label.offset_right = -24
	speed_label.offset_top = -80
	speed_label.offset_bottom = -20
	speed_label.add_theme_font_size_override("font_size", 34)
	speed_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.25))
	cl.add_child(speed_label)

	toast_label = Label.new()
	toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_label.offset_left = -260
	toast_label.offset_right = 260
	toast_label.offset_top = 82
	toast_label.offset_bottom = 142
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.add_theme_font_size_override("font_size", 42)
	toast_label.add_theme_color_override("font_color", Color(0.28, 0.96, 1.0))
	cl.add_child(toast_label)

	var hint := Label.new()
	hint.text = "WASD/Arrows: Drive  |  SPACE: Hydro-Drift + Turbo  |  R: Reset"
	hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint.offset_left = 24
	hint.offset_top = -36
	hint.offset_right = 680
	hint.offset_bottom = -12
	hint.add_theme_font_size_override("font_size", 15)
	cl.add_child(hint)


func _setup_sky_and_sun() -> void:
	var sun := get_node_or_null("SunLight") as DirectionalLight3D
	if sun == null:
		sun = DirectionalLight3D.new()
		sun.name = "SunLight"
		add_child(sun)
	# Dramatic low side sunlight -> lights rider from side & casts soft hand shadows on boat!
	sun.rotation_degrees = Vector3(-30.0, -72.0, 0.0)
	sun.light_color = Color(1.0, 0.95, 0.84)
	sun.light_energy = 1.28
	sun.shadow_enabled = true
	sun.shadow_blur = 3.2
	sun.shadow_opacity = 0.78
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = true

	# Restrain glow/glare so white ocean & wake foam texture stays crystal crisp!
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we and we.environment:
		we.environment.glow_enabled = true
		we.environment.glow_intensity = 0.24
		we.environment.glow_bloom = 0.06
