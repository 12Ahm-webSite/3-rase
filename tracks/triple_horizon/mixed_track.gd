class_name MixedTrack
extends Node3D

## Loads Track 04: Triple Horizon (Land + Sea + Air continuous closed circuit),
## animated ocean waves + seabed, 3 Transition Portals, and 12 Checkpoints!

signal checkpoint_crossed(vehicle: VehicleBase, cp_index: int)
signal portal_entered(vehicle: VehicleBase, target_mode: String, pos: Vector3, fwd: Vector3)

var track_name: String = "Track 04: Triple Horizon"
var total_laps: int = 3
var waypoints: Array[Vector3] = []
var waypoint_forwards: Array[Vector3] = []
var stages: Array[String] = []
var checkpoints: Array[Dictionary] = []
var start_slots: Array[Dictionary] = []
var portals: Array[Dictionary] = []
var ocean_mat: ShaderMaterial


func _ready() -> void:
	var scene_res := load("res://assets/tracks/triple_horizon/triple_horizon_track.glb") as PackedScene
	if scene_res:
		var inst := scene_res.instantiate()
		inst.name = "TripleHorizonModel"
		add_child(inst)
		PBRMaterialLibrary.apply_to_node(inst)

	_build_ocean()
	_load_json()
	_build_portals()
	_build_checkpoints()


func _build_ocean() -> void:
	var seabed := MeshInstance3D.new()
	seabed.name = "Mixed_Seabed"
	var sb_mesh := PlaneMesh.new()
	sb_mesh.size = Vector2(960.0, 960.0)
	seabed.mesh = sb_mesh
	seabed.position = Vector3(0.0, -4.5, 0.0)
	seabed.material_override = PBRMaterialLibrary.get_material("M_SeaSand")
	add_child(seabed)

	var ocean := MeshInstance3D.new()
	ocean.name = "Mixed_Ocean"
	var pm := PlaneMesh.new()
	pm.size = Vector2(960.0, 960.0)
	pm.subdivide_width = 108
	pm.subdivide_depth = 108
	ocean.mesh = pm
	var shader := load("res://assets/shaders/ocean_waves.gdshader") as Shader
	if shader:
		ocean_mat = ShaderMaterial.new()
		ocean_mat.shader = shader
		ocean.material_override = ocean_mat
	add_child(ocean)


func set_wave_time(t: float) -> void:
	if ocean_mat:
		ocean_mat.set_shader_parameter("wave_time", t)


func _load_json() -> void:
	var path := "res://tracks/triple_horizon/mixed_waypoints.json"
	if not FileAccess.file_exists(path):
		push_error("MixedTrack: Missing %s" % path)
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
	for st in parsed.get("stages", []):
		stages.append(str(st))
	for cp in parsed.get("checkpoints", []):
		checkpoints.append({
			"index": int(cp["index"]),
			"stage": str(cp.get("stage", "land")),
			"pos": Vector3(cp["pos"][0], cp["pos"][1], cp["pos"][2]),
			"radius": float(cp.get("radius", 24.0)),
		})
	for s in parsed.get("start_slots", []):
		start_slots.append({
			"pos": Vector3(s["pos"][0], s["pos"][1], s["pos"][2]),
			"fwd": Vector3(s["fwd"][0], s["fwd"][1], s["fwd"][2]).normalized(),
		})
	for pr in parsed.get("portals", []):
		portals.append({
			"name": str(pr["name"]),
			"target_mode": str(pr["target_mode"]),
			"pos": Vector3(pr["pos"][0], pr["pos"][1], pr["pos"][2]),
			"fwd": Vector3(pr["fwd"][0], pr["fwd"][1], pr["fwd"][2]).normalized(),
			"radius": float(pr.get("radius", 18.0)),
		})


func _build_portals() -> void:
	var cont := Node3D.new()
	cont.name = "TransitionPortals"
	add_child(cont)
	for pr in portals:
		var area := Area3D.new()
		area.name = pr["name"]
		area.position = pr["pos"]
		var col := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = pr["radius"]
		col.shape = sph
		area.add_child(col)
		cont.add_child(area)
		var tmode: String = pr["target_mode"]
		var ppos: Vector3 = pr["pos"]
		var pfwd: Vector3 = pr["fwd"]
		area.body_entered.connect(func(body: Node3D):
			if body is VehicleBase:
				portal_entered.emit(body as VehicleBase, tmode, ppos, pfwd)
		)


func _build_checkpoints() -> void:
	var cont := Node3D.new()
	cont.name = "MixedCheckpoints"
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
			if body is VehicleBase:
				checkpoint_crossed.emit(body as VehicleBase, idx)
		)


func get_start_slot(i: int) -> Dictionary:
	return start_slots[i % start_slots.size()] if not start_slots.is_empty() else {"pos": Vector3(-110, 5, 90), "fwd": Vector3(1, 0, 0)}


func get_nearest_pose(pos: Vector3) -> Dictionary:
	var best_i := 0
	var best_d := INF
	for i in range(waypoints.size()):
		var d := pos.distance_squared_to(waypoints[i])
		if d < best_d:
			best_d = d
			best_i = i
	return {
		"pos": waypoints[best_i],
		"fwd": waypoint_forwards[best_i],
		"stage": stages[best_i],
	}
