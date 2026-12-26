extends Node3D

## Phase 5 Signature Mode — MIXED RACE (Land Buggy -> Sea Boat -> Air Plane in ONE race!)
## Open scenes/mixed_race_prototype.tscn and press F6 to play Track 04: Triple Horizon!

var track: MixedTrack
var racers: Array[MixedRacer] = []
var player: MixedRacer
var camera: Camera3D
var _wave_clock: float = 0.0
var _smooth_fwd: Vector3 = Vector3.RIGHT
var _cp_mgr := CheckpointManager.new()

var _mode_label: Label
var _pos_label: Label
var _lap_label: Label
var _speed_label: Label
var _item_label: Label
var _toast_label: Label
var _toast_fade: float = 0.0
var _reflection_probe: ReflectionProbe
var _projectiles_root: Node3D
var _powerup_boxes: Array[PowerupBox] = []
var _item_rng := RandomNumberGenerator.new()


func _ready() -> void:
	for pname in ["TripleHorizonPreview", "OceanPreview", "BuggyPreview"]:
		var prev := get_node_or_null(pname)
		if prev:
			prev.queue_free()

	_setup_lighting()

	track = MixedTrack.new()
	track.name = "TripleHorizonTrack"
	add_child(track)
	track.portal_entered.connect(_on_portal_entered)
	track.checkpoint_crossed.connect(_on_checkpoint_crossed)
	_cp_mgr.setup(12, 3)

	_projectiles_root = Node3D.new()
	_projectiles_root.name = "MixedProjectiles"
	add_child(_projectiles_root)
	_item_rng.randomize()
	_prewarm_shaders()
	_spawn_powerup_boxes()

	var ch := PlayerConfig.get_character()
	var lv := PlayerConfig.get_land_vehicle()
	var sv := PlayerConfig.get_sea_vehicle()
	var av := PlayerConfig.get_air_vehicle()
	var roster := [
		{"name": ch["name"], "player": true, "col": lv["color"], "lane": 0.0, "skill": 1.0},
		{"name": "Turbo Blue", "player": false, "col": Color(0.14, 0.48, 0.94), "lane": -3.2, "skill": 0.96},
		{"name": "Sun Spark", "player": false, "col": Color(0.96, 0.78, 0.12), "lane": 3.2, "skill": 0.92},
		{"name": "Wave Dash", "player": false, "col": Color(0.16, 0.80, 0.34), "lane": 0.0, "skill": 0.88},
	]
	for i in range(roster.size()):
		var cfg: Dictionary = roster[i]
		var r := MixedRacer.new()
		add_child(r)
		if cfg["player"]:
			r.setup(cfg["name"], true, track, cfg["col"], cfg["lane"], cfg["skill"], lv["model_path"], sv["model_path"], av["model_path"], ch["model_path"])
			if ch["model_path"].contains("void_lord"):
				r.driver.set_tint_variant(ch["vest"])
		else:
			r.setup(cfg["name"], false, track, cfg["col"], cfg["lane"], cfg["skill"])
		r.projectiles_root = _projectiles_root
		r.all_racers_ref = racers
		r.reset_for_race(track.get_start_slot(i))
		r.mode_changed.connect(_on_racer_mode_changed)
		if cfg["player"]:
			r.item_changed.connect(_on_player_item_changed)
			r.combat_event.connect(func(_rc, msg): _toast(msg))
		racers.append(r)
		if cfg["player"]:
			player = r

	camera = Camera3D.new()
	camera.current = true
	camera.far = 1200.0
	camera.fov = 72.0
	add_child(camera)
	_smooth_fwd = player.active_vehicle.get_forward_dir()

	_reflection_probe = ReflectionProbe.new()
	_reflection_probe.size = Vector3(50.0, 32.0, 50.0)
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
	for r in racers:
		r.set_wave_time(_wave_clock)

	# Live continuous ranking across ALL 3 vehicle environments without resetting!
	_update_positions()

	var v := player.active_vehicle
	if v == null:
		return
	var fwd := v.get_forward_dir()
	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z).normalized()
	_smooth_fwd = _smooth_fwd.slerp(flat_fwd, clampf(6.5 * delta, 0.0, 1.0)).normalized()

	var dist := 7.2
	var h := 3.1
	if player.active_mode == "sea":
		dist = 9.5; h = 4.0
	elif player.active_mode == "air":
		dist = 12.2; h = 3.8

	var desired := v.global_position - _smooth_fwd * dist + Vector3(0.0, h, 0.0)
	camera.global_position = camera.global_position.lerp(desired, clampf(8.5 * delta, 0.0, 1.0))
	camera.look_at(v.global_position + _smooth_fwd * 5.0 + Vector3(0.0, 1.2, 0.0), Vector3.UP)
	var target_fov := 88.0 if v.boost_timer > 0.0 else 73.0
	camera.fov = lerpf(camera.fov, target_fov, clampf(6.0 * delta, 0.0, 1.0))

	if _reflection_probe:
		_reflection_probe.global_position = v.global_position + Vector3(0, 2.0, 0)

	if _pos_label:
		_pos_label.text = "%s / %d" % [_ordinal(player.race_position), racers.size()]
	if _lap_label:
		_lap_label.text = "LAP %d / 3" % mini(player.lap, 3)
	if _speed_label:
		_speed_label.text = "%d KM/H" % int(round(v.current_speed * 3.6))
	if _mode_label:
		match player.active_mode:
			"land": _mode_label.text = "LAND  •  %s" % PlayerConfig.get_land_vehicle()["name"].to_upper()
			"sea": _mode_label.text = "SEA  •  %s" % PlayerConfig.get_sea_vehicle()["name"].to_upper()
			"air": _mode_label.text = "AIR  •  %s" % PlayerConfig.get_air_vehicle()["name"].to_upper()
	if _toast_fade > 0.0:
		_toast_fade -= delta
		_toast_label.modulate.a = clampf(_toast_fade * 1.4, 0.0, 1.0)


func _prewarm_shaders() -> void:
	VoidBomb.ensure_cache()
	HomingRocket.ensure_cache()
	OilTrap.ensure_cache()
	var w := Node3D.new()
	w.position = Vector3(0, -120, 0)
	add_child(w)
	var b := VoidBomb.new(); b.lifetime = 0.25; w.add_child(b)
	var r := HomingRocket.new(); r.lifetime = 0.25; w.add_child(r)
	var t := OilTrap.new(); t.lifetime = 0.25; w.add_child(t)
	var w_ref: WeakRef = weakref(w)
	get_tree().create_timer(0.35).timeout.connect(func():
		var obj: Object = w_ref.get_ref()
		if obj != null:
			(obj as Node).queue_free()
	)


func _spawn_powerup_boxes() -> void:
	if track.waypoints.size() < 100:
		return
	var root_pb := Node3D.new()
	root_pb.name = "MixedPowerupBoxes"
	add_child(root_pb)
	# 6 rows x 3 boxes = 18 pickups spanning LAND, SEA, AND AIR!
	var rows := [8, 26, 48, 64, 88, 104]
	for wp_i in rows:
		var base_p: Vector3 = track.waypoints[wp_i]
		var fwd: Vector3 = track.waypoint_forwards[wp_i]
		var right := Vector3(-fwd.z, 0.0, fwd.x).normalized()
		for lat in [-5.0, 0.0, 5.0]:
			var box := PowerupBox.new()
			box.position = base_p + right * lat
			box.picked_up.connect(func(_b: PowerupBox, veh: VehicleBase):
				var racer := veh.get_parent() as MixedRacer
				if racer == null:
					return
				var it := WeaponTypes.roll_for_position(racer.race_position, racers.size(), _item_rng)
				racer.grant_item(it)
			)
			root_pb.add_child(box)
			_powerup_boxes.append(box)


func _on_player_item_changed(_r: MixedRacer, item: WeaponTypes.Item) -> void:
	if _item_label == null:
		return
	if item == WeaponTypes.Item.NONE:
		_item_label.text = "[E] ITEM: EMPTY"
		_item_label.add_theme_color_override("font_color", Color(0.72, 0.78, 0.88))
	else:
		_item_label.text = "[E] FIRE: %s!" % WeaponTypes.get_display_name(item)
		_item_label.add_theme_color_override("font_color", WeaponTypes.get_color(item))


func _on_portal_entered(veh: VehicleBase, target_mode: String, ppos: Vector3, pfwd: Vector3) -> void:
	for r in racers:
		if r.active_vehicle == veh:
			r.switch_mode(target_mode, ppos, pfwd)
			return


func _on_racer_mode_changed(r: MixedRacer, new_mode: String) -> void:
	if r == player:
		match new_mode:
			"sea": _toast("SPLASHDOWN  →  VOID WAVE BOAT!")
			"air": _toast("TAKEOFF  →  VOID STRIKER PLANE!")
			"land": _toast("TOUCHDOWN  →  BUGGY 01!")


func _on_checkpoint_crossed(veh: VehicleBase, cp_index: int) -> void:
	for r in racers:
		if r.active_vehicle == veh:
			var res := _cp_mgr.try_advance(r, cp_index)
			if res["lap_completed"] and r == player:
				_toast("FINISH!" if res["finished"] else "LAP %d / 3!" % r.lap)
			return


func _update_positions() -> void:
	var scored: Array = []
	for r in racers:
		var next_cp := (r.checkpoint_index + 1) % 12
		var np: Vector3 = track.checkpoints[next_cp]["pos"]
		var d := r.active_vehicle.global_position.distance_to(np)
		var sc := float(r.lap) * 10000.0 + float(r.checkpoint_index) * 500.0 - clampf(d, 0.0, 490.0)
		scored.append({"r": r, "s": sc})
	scored.sort_custom(func(a, b): return a["s"] > b["s"])
	for i in range(scored.size()):
		scored[i]["r"].race_position = i + 1


func _toast(msg: String) -> void:
	if _toast_label:
		_toast_label.text = msg
		_toast_fade = 2.0


func _build_hud() -> void:
	var cl := CanvasLayer.new()
	add_child(cl)
	var card := PanelContainer.new()
	card.position = Vector2(20, 20)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.16, 0.76)
	sb.border_color = Color(0.5, 0.9, 1.0, 0.45)
	sb.border_width_left = 2; sb.border_width_top = 2; sb.border_width_right = 2; sb.border_width_bottom = 2
	sb.corner_radius_top_left = 12; sb.corner_radius_top_right = 12; sb.corner_radius_bottom_left = 12; sb.corner_radius_bottom_right = 12
	sb.content_margin_left = 16; sb.content_margin_right = 16; sb.content_margin_top = 10; sb.content_margin_bottom = 10
	card.add_theme_stylebox_override("panel", sb)
	cl.add_child(card)
	var vb := VBoxContainer.new()
	card.add_child(vb)
	_pos_label = _lbl("1st / 4", 34, Color(1.0, 0.86, 0.25))
	_lap_label = _lbl("LAP 1 / 3", 20, Color(1, 1, 1))
	_mode_label = _lbl("LAND  •  BUGGY 01", 18, Color(0.32, 0.94, 1.0))
	_item_label = _lbl("[E] ITEM: EMPTY", 18, Color(0.72, 0.78, 0.88))
	vb.add_child(_pos_label); vb.add_child(_lap_label); vb.add_child(_mode_label); vb.add_child(_item_label)

	var hint := _lbl("WASD: Move  |  SPACE: Drift  |  E: Fire/Throw Weapon  |  Q: 360° Barrel Roll (Plane)  |  R: Reset", 15, Color(0.95, 0.97, 1.0, 0.92))
	hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint.offset_left = 20; hint.offset_top = -36; hint.offset_right = 880; hint.offset_bottom = -12
	cl.add_child(hint)

	_speed_label = _lbl("0 KM/H", 34, Color(1.0, 0.74, 0.24))
	_speed_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_speed_label.offset_left = -220; _speed_label.offset_right = -24
	_speed_label.offset_top = -76; _speed_label.offset_bottom = -20
	cl.add_child(_speed_label)

	_toast_label = _lbl("", 38, Color(0.34, 0.96, 1.0))
	_toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_label.offset_left = -400; _toast_label.offset_right = 400
	_toast_label.offset_top = 74; _toast_label.offset_bottom = 140
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cl.add_child(_toast_label)


func _lbl(txt: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.08, 0.95))
	l.add_theme_constant_override("outline_size", 4)
	return l


static func _ordinal(n: int) -> String:
	match n:
		1: return "1st"
		2: return "2nd"
		3: return "3rd"
		_: return "%dth" % n


func _setup_lighting() -> void:
	var sun := get_node_or_null("SunLight") as DirectionalLight3D
	if sun == null:
		sun = DirectionalLight3D.new()
		sun.name = "SunLight"
		add_child(sun)
	sun.rotation_degrees = Vector3(-34.0, -64.0, 0.0)
	sun.light_energy = 1.32
	sun.shadow_enabled = true
	sun.shadow_blur = 3.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = true
