extends Node3D

## Phase 3 Playable Air Race Prototype — Track 02: Sky Archipelago (SkyDrift Arcade!)
## Press F5 inside air_race_prototype.tscn (or open from editor) to fly Void Striker!

var track: AirTrack
var player_plane: AirVehicle
var ai_planes: Array[AirVehicle] = []
var ai_drivers: Array[AirAIDriver] = []
var camera: Camera3D
var status_label: Label
var speed_label: Label
var toast_label: Label
var _toast_fade: float = 0.0
var _smooth_fwd: Vector3 = Vector3.FORWARD
var _reflection_probe: ReflectionProbe
var _motion_blur_rect: ColorRect


func _ready() -> void:
	_setup_sky_and_sun()

	# Hide editor-only preview nodes (runtime AirTrack & Player_VoidStriker replace them cleanly)
	for preview_name in ["SkyArchipelagoPreview", "VoidStrikerPreview"]:
		var prev := get_node_or_null(preview_name)
		if prev:
			prev.queue_free()

	track = AirTrack.new()
	track.name = "SkyArchipelagoTrack"
	add_child(track)
	track.boost_ring_passed.connect(_on_ring_passed)

	# Player using saved Garage loadout (character + custom air vehicle!)
	var ch := PlayerConfig.get_character()
	var av := PlayerConfig.get_air_vehicle()
	player_plane = AirVehicle.new()
	player_plane.name = "Player_VoidStriker"
	player_plane.model_path = av["model_path"]
	add_child(player_plane)
	if av["model_path"].contains("plane_01"):
		player_plane.set_body_color(av["color"])
	var seat := player_plane.get_driver_seat()
	if seat:
		var vl := VoidLordDriver.new()
		vl.model_path = ch["model_path"]
		seat.add_child(vl)
		if ch["model_path"].contains("void_lord"):
			vl.set_tint_variant(ch["vest"])
	var pslot := track.get_start_slot(0)
	player_plane.reset_to_pose(pslot["pos"], pslot["fwd"])
	player_plane.can_drive = true

	# 3 AI Planes in Storm Dart Red, Aero Hopper Yellow, and Emerald Green
	var ai_colors := [Color(0.92, 0.18, 0.16), Color(0.96, 0.80, 0.14), Color(0.18, 0.82, 0.36)]
	for i in range(3):
		var ap := AirVehicle.new()
		ap.name = "AI_Plane_%d" % i
		add_child(ap)
		ap.set_body_color(ai_colors[i])
		var slot := track.get_start_slot(i + 1)
		ap.reset_to_pose(slot["pos"], slot["fwd"])
		ap.can_drive = true
		ai_planes.append(ap)

		var ad := AirAIDriver.new()
		ad.setup(track.waypoints, -5.0 + i * 5.0, -1.5 + i * 1.5, 0.96)
		ai_drivers.append(ad)

	camera = Camera3D.new()
	camera.current = true
	camera.far = 1200.0
	camera.fov = 74.0
	add_child(camera)
	_smooth_fwd = player_plane.get_forward_dir()

	_reflection_probe = ReflectionProbe.new()
	_reflection_probe.name = "RealtimePlaneReflectionProbe"
	_reflection_probe.size = Vector3(52.0, 36.0, 52.0)
	_reflection_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	add_child(_reflection_probe)

	var gr_shader := load("res://assets/shaders/god_rays.gdshader") as Shader
	if gr_shader != null:
		var gm := ShaderMaterial.new()
		gm.shader = gr_shader
		var qm := QuadMesh.new()
		qm.size = Vector2(36.0, 170.0)
		for p in [Vector3(-60, 72, 40), Vector3(70, 82, 30), Vector3(80, 92, -60), Vector3(-70, 82, -55)]:
			var mi := MeshInstance3D.new()
			mi.mesh = qm
			mi.material_override = gm
			mi.position = p
			mi.rotation_degrees = Vector3(20.0, -28.0, -24.0)
			add_child(mi)

	_build_hud()
	add_child(MobileControlsOverlay.new())


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_tree().change_scene_to_file("res://ui/menus/main_menu.tscn")


func _physics_process(delta: float) -> void:
	var inp := RacerInput.from_player()
	if inp.respawn:
		var pose := track.get_nearest_pose(player_plane.global_position)
		player_plane.reset_to_pose(pose["pos"], pose["fwd"])
	player_plane.apply_input(inp, delta)

	for i in range(ai_planes.size()):
		var ai_inp := ai_drivers[i].compute_input(ai_planes[i], delta)
		ai_planes[i].apply_input(ai_inp, delta)

	# Smooth SkyDrift-style chase camera
	var fwd := player_plane.get_forward_dir()
	_smooth_fwd = _smooth_fwd.slerp(fwd, clampf(6.5 * delta, 0.0, 1.0)).normalized()
	var desired := player_plane.global_position - _smooth_fwd * 12.5 + Vector3(0.0, 3.8, 0.0)
	camera.global_position = camera.global_position.lerp(desired, clampf(8.5 * delta, 0.0, 1.0))
	camera.look_at(player_plane.global_position + _smooth_fwd * 8.0, Vector3.UP)
	var target_fov := 90.0 if player_plane.boost_timer > 0.0 else 74.0
	camera.fov = lerpf(camera.fov, target_fov, clampf(6.0 * delta, 0.0, 1.0))

	if _reflection_probe:
		_reflection_probe.global_position = player_plane.global_position
	if _motion_blur_rect and _motion_blur_rect.material is ShaderMaterial:
		var blur := 0.018 if player_plane.boost_timer > 0.0 else clampf((player_plane.current_speed - 45.0) / 40.0, 0.0, 1.0) * 0.009
		(_motion_blur_rect.material as ShaderMaterial).set_shader_parameter("blur_strength", blur)

	if speed_label:
		speed_label.text = "%d KTS" % int(round(player_plane.current_speed * 2.8))
	if status_label:
		status_label.text = "SKY ARCHIPELAGO  |  ALT: %dm  |  CHAIN: x%d" % [int(player_plane.global_position.y), maxi(1, player_plane.boost_chain)]
	if _toast_fade > 0.0:
		_toast_fade -= delta
		toast_label.modulate.a = clampf(_toast_fade * 1.4, 0.0, 1.0)


func _on_ring_passed(plane: AirVehicle, chain: int) -> void:
	if plane == player_plane and toast_label:
		toast_label.text = "BOOST RING!  x%d" % chain
		_toast_fade = 1.4


func _build_hud() -> void:
	var cl := CanvasLayer.new()
	add_child(cl)
	var mb_shader := load("res://assets/shaders/motion_blur.gdshader") as Shader
	if mb_shader != null:
		_motion_blur_rect = ColorRect.new()
		_motion_blur_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_motion_blur_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mb_mat := ShaderMaterial.new()
		mb_mat.shader = mb_shader
		_motion_blur_rect.material = mb_mat
		cl.add_child(_motion_blur_rect)
	status_label = Label.new()
	status_label.position = Vector2(24, 20)
	status_label.add_theme_font_size_override("font_size", 24)
	status_label.add_theme_color_override("font_color", Color(0.45, 0.94, 1.0))
	cl.add_child(status_label)

	speed_label = Label.new()
	speed_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	speed_label.offset_left = -220
	speed_label.offset_right = -24
	speed_label.offset_top = -80
	speed_label.offset_bottom = -20
	speed_label.add_theme_font_size_override("font_size", 34)
	speed_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.22))
	cl.add_child(speed_label)

	toast_label = Label.new()
	toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_label.offset_left = -260
	toast_label.offset_right = 260
	toast_label.offset_top = 80
	toast_label.offset_bottom = 140
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.add_theme_font_size_override("font_size", 42)
	toast_label.add_theme_color_override("font_color", Color(0.28, 0.95, 1.0))
	cl.add_child(toast_label)

	var hint := Label.new()
	hint.text = "A/D: Bank & Turn  |  W/S: Climb/Dive  |  SPACE: Air Drift  |  R: Reset"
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
		sun.rotation_degrees = Vector3(-45, -35, 0)
		sun.light_energy = 1.4
		add_child(sun)
	sun.shadow_enabled = true
	sun.shadow_blur = 2.6
	sun.shadow_opacity = 0.80
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = true

	if get_node_or_null("WorldEnvironment") == null:
		var we := WorldEnvironment.new()
		we.name = "WorldEnvironment"
		var env := Environment.new()
		env.background_mode = Environment.BG_SKY
		var sky := Sky.new()
		var shader := load("res://assets/shaders/raymarch_clouds_sky.gdshader") as Shader
		if shader:
			var sm := ShaderMaterial.new()
			sm.shader = shader
			sky.sky_material = sm
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_energy = 0.85
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.glow_enabled = true
		we.environment = env
		add_child(we)
