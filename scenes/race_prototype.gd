extends Node3D

## Phase 1 Playable Land Prototype — Track 01: Sand Valley
## Spawns vibrant stylized desert lighting, Sand Valley track, Void Lord (Player),
## AI competitors, ChaseCamera, RaceManager, and RaceHUD.

@export_range(1, 3) var ai_competitor_count: int = 3

var track: TrackBase
var race_manager: RaceManager
var chase_camera: ChaseCamera
var hud: RaceHUD
var _crates: Array[VoronoiCrate] = []
var _powerup_boxes: Array[PowerupBox] = []
var _projectiles_root: Node3D
var _item_rng := RandomNumberGenerator.new()
var _reflection_probe: ReflectionProbe
var _player_ref: RacerController


func _ready() -> void:
	_setup_lighting_and_sky()

	var preview := get_node_or_null("SandValleyPreview")
	if preview:
		preview.queue_free()

	track = TrackBase.new()
	track.name = "SandValleyTrack"
	add_child(track)

	# GPU Instancing: 300 stylized desert rocks & shrubs rendered in 2 draw calls
	var inst_props := InstancedDesertProps.new()
	inst_props.name = "InstancedDesertProps"
	add_child(inst_props)
	inst_props.populate(track)

	_spawn_voronoi_crates()

	_projectiles_root = Node3D.new()
	_projectiles_root.name = "Projectiles"
	add_child(_projectiles_root)
	_item_rng.randomize()
	_prewarm_projectile_shaders()
	_spawn_powerup_boxes()

	var racers_root := Node3D.new()
	racers_root.name = "Racers"
	add_child(racers_root)

	var racers: Array[RacerController] = []

	# Player using saved Garage loadout (character + land vehicle color!)
	var ch := PlayerConfig.get_character()
	var lv := PlayerConfig.get_land_vehicle()
	var player := RacerController.new()
	racers_root.add_child(player)
	player.setup(ch["name"], true, track, lv["color"], ch["vest"], 0.0, 0.94, lv["model_path"], ch["model_path"])
	player.projectiles_root = _projectiles_root
	_player_ref = player
	racers.append(player)

	# AI Competitors in distinct stylized arcade colors
	var ai_roster := [
		{"name": "Turbo Blue", "body": Color(0.14, 0.48, 0.94), "vest": Color(0.12, 0.42, 0.85), "lane": -2.4, "skill": 0.93},
		{"name": "Dune Spark", "body": Color(0.96, 0.78, 0.12), "vest": Color(0.88, 0.52, 0.10), "lane": 2.4, "skill": 0.89},
		{"name": "Oasis Dash", "body": Color(0.18, 0.78, 0.34), "vest": Color(0.16, 0.62, 0.32), "lane": 0.0, "skill": 0.85},
	]
	for i in range(mini(ai_competitor_count, ai_roster.size())):
		var cfg: Dictionary = ai_roster[i]
		var ai_racer := RacerController.new()
		racers_root.add_child(ai_racer)
		ai_racer.setup(cfg["name"], false, track, cfg["body"], cfg["vest"], cfg["lane"], cfg["skill"])
		racers.append(ai_racer)

	for r in racers:
		r.projectiles_root = _projectiles_root

	race_manager = RaceManager.new()
	race_manager.name = "RaceManager"
	add_child(race_manager)
	race_manager.setup_race(track, racers)

	chase_camera = ChaseCamera.new()
	chase_camera.name = "ChaseCamera"
	chase_camera.target = player.vehicle
	chase_camera.current = true
	chase_camera.far = 900.0
	add_child(chase_camera)
	chase_camera.snap_to_target()

	hud = RaceHUD.new()
	hud.name = "RaceHUD"
	add_child(hud)
	hud.bind(race_manager)
	race_manager.race_started.connect(_reset_crates)
	_setup_realtime_reflection_and_god_rays()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_tree().change_scene_to_file("res://ui/menus/main_menu.tscn")


func _process(_delta: float) -> void:
	if _reflection_probe and _player_ref and _player_ref.vehicle:
		_reflection_probe.global_position = _player_ref.vehicle.global_position + Vector3(0.0, 2.5, 0.0)


func _setup_realtime_reflection_and_god_rays() -> void:
	# Real-time ReflectionProbe tracking the player buggy so clear-coat paint mirrors the world!
	_reflection_probe = ReflectionProbe.new()
	_reflection_probe.name = "RealtimeCarReflectionProbe"
	_reflection_probe.size = Vector3(48.0, 28.0, 48.0)
	# UPDATE_ONCE eliminates the heavy 6-cubemap-per-frame stall on race start!
	_reflection_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	_reflection_probe.intensity = 1.0
	add_child(_reflection_probe)

	# Stylized volumetric God Rays (angled additive sunbeams across the desert valley)
	var gr_shader := load("res://assets/shaders/god_rays.gdshader") as Shader
	if gr_shader != null:
		var gr_root := Node3D.new()
		gr_root.name = "GodRays"
		var gm := ShaderMaterial.new()
		gm.shader = gr_shader
		var qm := QuadMesh.new()
		qm.size = Vector2(28.0, 145.0)
		var ray_spots := [
			Vector3(-45, 58, 70), Vector3(65, 62, 55), Vector3(135, 60, -45),
			Vector3(10, 66, -120), Vector3(-115, 58, -10), Vector3(-95, 58, 120),
		]
		for p in ray_spots:
			var mi := MeshInstance3D.new()
			mi.mesh = qm
			mi.material_override = gm
			mi.position = p
			mi.rotation_degrees = Vector3(22.0, -30.0, -24.0)
			gr_root.add_child(mi)
		add_child(gr_root)


func _spawn_voronoi_crates() -> void:
	if track.waypoints.size() < 120:
		return
	var crates_root := Node3D.new()
	crates_root.name = "VoronoiCrates"
	add_child(crates_root)

	# Place clusters of destructible sandstone crates along visible straights & corners
	var spots := [8, 9, 28, 29, 54, 55, 86, 87, 114, 115, 136, 137]
	for idx in range(spots.size()):
		var wp_i: int = spots[idx] % track.waypoints.size()
		var base_p: Vector3 = track.waypoints[wp_i]
		var fwd: Vector3 = track.waypoint_forwards[wp_i]
		var right := Vector3(-fwd.z, 0.0, fwd.x)
		var lat := (-3.0 if (idx % 2 == 0) else 3.0)
		var crate := VoronoiCrate.new()
		crate.name = "Crate_%02d" % idx
		crate.position = base_p + right * lat
		crate.shattered.connect(func(_c: VoronoiCrate, hitter: VehicleBase):
			hitter.apply_boost(1.22, 0.65)
			if race_manager and race_manager.sfx and race_manager.player_racer and hitter == race_manager.player_racer.vehicle:
				race_manager.sfx.play_boost(1.35)
		)
		crates_root.add_child(crate)
		_crates.append(crate)


func _reset_crates() -> void:
	for c in _crates:
		if is_instance_valid(c):
			c.reset_crate()
	for pb in _powerup_boxes:
		if is_instance_valid(pb):
			pb.reset_box()
	if _projectiles_root:
		for child in _projectiles_root.get_children():
			child.queue_free()


func _prewarm_projectile_shaders() -> void:
	## Compile VoidBomb, HomingRocket & OilTrap PSOs once at race start (prevents first-throw freeze!).
	VoidBomb.ensure_cache()
	HomingRocket.ensure_cache()
	OilTrap.ensure_cache()
	var warm_root := Node3D.new()
	warm_root.name = "ShaderWarmup"
	warm_root.position = Vector3(0.0, -80.0, 0.0)
	add_child(warm_root)

	var b := VoidBomb.new()
	b.lifetime = 0.25
	warm_root.add_child(b)
	var r := HomingRocket.new()
	r.lifetime = 0.25
	warm_root.add_child(r)
	var t := OilTrap.new()
	t.lifetime = 0.25
	warm_root.add_child(t)
	var warm_ref: WeakRef = weakref(warm_root)
	get_tree().create_timer(0.35).timeout.connect(func():
		var obj: Object = warm_ref.get_ref()
		if obj != null:
			(obj as Node).queue_free()
	)


func _spawn_powerup_boxes() -> void:
	if track.waypoints.size() < 120:
		return
	var root_pb := Node3D.new()
	root_pb.name = "PowerupBoxes"
	add_child(root_pb)

	# 5 arcade item-box rows across the circuit (3 boxes wide per row = 15 pickups!)
	var rows := [5, 36, 68, 102, 132]
	var lane_offsets := [-4.0, 0.0, 4.0]
	for wp_i in rows:
		var idx: int = wp_i % track.waypoints.size()
		var base_p: Vector3 = track.waypoints[idx]
		var fwd: Vector3 = track.waypoint_forwards[idx]
		var right := Vector3(-fwd.z, 0.0, fwd.x)
		for lat in lane_offsets:
			var box := PowerupBox.new()
			box.position = base_p + right * lat
			box.picked_up.connect(func(_b: PowerupBox, veh: VehicleBase):
				var racer := veh.get_parent() as RacerController
				if racer == null:
					return
				var rolled := WeaponTypes.roll_for_position(racer.race_position, race_manager.racers.size(), _item_rng)
				racer.grant_item(rolled)
			)
			root_pb.add_child(box)
			_powerup_boxes.append(box)


func _setup_lighting_and_sky() -> void:
	var sun := get_node_or_null("SunLight") as DirectionalLight3D
	if sun == null:
		sun = DirectionalLight3D.new()
		sun.name = "SunLight"
		sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
		sun.light_color = Color(1.0, 0.96, 0.88)
		sun.light_energy = 1.35
		add_child(sun)
	# Crisp cinematic soft shadows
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
		var cloud_shader := load("res://assets/shaders/raymarch_clouds_sky.gdshader") as Shader
		if cloud_shader != null:
			var sky_mat := ShaderMaterial.new()
			sky_mat.shader = cloud_shader
			sky.sky_material = sky_mat
		else:
			var sky_mat := ProceduralSkyMaterial.new()
			sky_mat.sky_top_color = Color(0.16, 0.56, 0.94)
			sky_mat.sky_horizon_color = Color(0.76, 0.88, 0.98)
			sky.sky_material = sky_mat
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_energy = 0.75
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.glow_enabled = true
		env.glow_intensity = 0.45
		env.glow_bloom = 0.15
		we.environment = env
		add_child(we)
