class_name AirTrack
extends Node3D

## Loads Sky Archipelago GLB + 3D air_waypoints.json and spawns spherical Checkpoints
## & octagonal Boost Ring Area3D triggers with Boost Chain multiplier!

signal checkpoint_crossed(vehicle: AirVehicle, cp_index: int)
signal boost_ring_passed(vehicle: AirVehicle, chain: int)

var track_name: String = "Track 02: Sky Archipelago"
var total_laps: int = 3
var waypoints: Array[Vector3] = []
var waypoint_forwards: Array[Vector3] = []
var checkpoints: Array[Dictionary] = []
var start_slots: Array[Dictionary] = []
var boost_rings: Array[Dictionary] = []


func _ready() -> void:
	var scene_res := load("res://assets/tracks/sky_archipelago/sky_archipelago_track.glb") as PackedScene
	if scene_res:
		var inst := scene_res.instantiate()
		inst.name = "SkyArchipelagoModel"
		add_child(inst)
		PBRMaterialLibrary.apply_to_node(inst)
		_apply_fractal_lighting(inst)

	_load_json()
	_build_checkpoints()
	_build_boost_rings()
	_build_island_colliders()


func _build_island_colliders() -> void:
	## Solid Jolt colliders on floating islands & crystal spire so planes can't fly through rock!
	var col_root := StaticBody3D.new()
	col_root.name = "AirObstacleColliders"
	add_child(col_root)
	var specs := [
		{"pos": Vector3(-95, 6, 72), "r": 36.0, "h": 24.0},     # Island_StartFinish (below flight deck)
		{"pos": Vector3(-112, 26, -68), "r": 34.0, "h": 26.0},  # Island_TropicalBackLeft
		{"pos": Vector3(0, 8, -10), "r": 26.0, "h": 24.0},      # Island_CenterBridge
		{"pos": Vector3(108, 42, -66), "r": 16.0, "h": 92.0},   # CrystalSpire_Landmark
	]
	for s in specs:
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = s["r"]
		cyl.height = s["h"]
		cs.shape = cyl
		cs.position = s["pos"]
		col_root.add_child(cs)


func _apply_fractal_lighting(root_node: Node) -> void:
	var crys_shader := load("res://assets/shaders/fractal_lighting_crystal.gdshader") as Shader
	var water_shader := load("res://assets/shaders/fractal_lighting_water.gdshader") as Shader
	var crys_mat: ShaderMaterial
	var ring_mat: ShaderMaterial
	var water_mat: ShaderMaterial
	if crys_shader:
		crys_mat = ShaderMaterial.new()
		crys_mat.shader = crys_shader
		crys_mat.set_shader_parameter("base_color", Color(0.14, 0.78, 1.0))
		crys_mat.set_shader_parameter("emission_strength", 2.2)
		ring_mat = ShaderMaterial.new()
		ring_mat.shader = crys_shader
		ring_mat.set_shader_parameter("base_color", Color(0.16, 0.90, 0.96))
		ring_mat.set_shader_parameter("highlight_color", Color(1.0, 0.95, 0.65))
		ring_mat.set_shader_parameter("emission_strength", 1.9)
	if water_shader:
		water_mat = ShaderMaterial.new()
		water_mat.shader = water_shader

	var stack := [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				for i in range(mi.mesh.get_surface_count()):
					var m := mi.get_active_material(i)
					if m == null:
						continue
					if m.resource_name == "M_SkyCrystal" and crys_mat:
						mi.set_surface_override_material(i, crys_mat)
					elif m.resource_name == "M_RingCyan" and ring_mat:
						mi.set_surface_override_material(i, ring_mat)
					elif m.resource_name == "M_SkyWaterfall" and water_mat:
						mi.set_surface_override_material(i, water_mat)
		for c in n.get_children():
			stack.append(c)


func _load_json() -> void:
	var path := "res://tracks/sky_archipelago/air_waypoints.json"
	if not FileAccess.file_exists(path):
		push_error("AirTrack: Missing %s" % path)
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	track_name = str(parsed.get("track_name", track_name))
	total_laps = int(parsed.get("laps", 3))
	for p in parsed.get("waypoints", []):
		waypoints.append(Vector3(p[0], p[1], p[2]))
	for f in parsed.get("waypoint_forwards", []):
		waypoint_forwards.append(Vector3(f[0], f[1], f[2]).normalized())
	for cp in parsed.get("checkpoints", []):
		checkpoints.append({
			"index": int(cp["index"]),
			"pos": Vector3(cp["pos"][0], cp["pos"][1], cp["pos"][2]),
			"radius": float(cp.get("radius", 24.0)),
		})
	for s in parsed.get("start_slots", []):
		start_slots.append({
			"pos": Vector3(s["pos"][0], s["pos"][1], s["pos"][2]),
			"fwd": Vector3(s["fwd"][0], s["fwd"][1], s["fwd"][2]).normalized(),
		})
	for r in parsed.get("boost_rings", []):
		boost_rings.append({
			"pos": Vector3(r["pos"][0], r["pos"][1], r["pos"][2]),
			"radius": float(r.get("radius", 15.5)),
		})


func _build_checkpoints() -> void:
	var cont := Node3D.new()
	cont.name = "AirCheckpoints"
	add_child(cont)
	for cp in checkpoints:
		var area := Area3D.new()
		var idx: int = cp["index"]
		area.position = cp["pos"]
		var col := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = cp["radius"]
		col.shape = sph
		area.add_child(col)
		cont.add_child(area)
		area.body_entered.connect(func(body: Node3D):
			if body is AirVehicle:
				checkpoint_crossed.emit(body as AirVehicle, idx)
		)


func _build_boost_rings() -> void:
	var cont := Node3D.new()
	cont.name = "AirBoostRings"
	add_child(cont)
	for r in boost_rings:
		var area := Area3D.new()
		area.position = r["pos"]
		var col := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = r["radius"]
		col.shape = sph
		area.add_child(col)
		cont.add_child(area)
		area.body_entered.connect(func(body: Node3D):
			if body is AirVehicle:
				var plane := body as AirVehicle
				plane.apply_ring_boost()
				boost_ring_passed.emit(plane, plane.boost_chain)
		)


func get_start_slot(i: int) -> Dictionary:
	return start_slots[i % start_slots.size()] if not start_slots.is_empty() else {"pos": Vector3(0, 36, 0), "fwd": Vector3.FORWARD}


func get_nearest_pose(pos: Vector3) -> Dictionary:
	var best_i := 0
	var best_d := INF
	for i in range(waypoints.size()):
		var d := pos.distance_squared_to(waypoints[i])
		if d < best_d:
			best_d = d
			best_i = i
	return {"pos": waypoints[best_i], "fwd": waypoint_forwards[best_i]}
