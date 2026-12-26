class_name SeaTrack
extends Node3D

## Loads Coral Harbor GLB, animated ocean_waves.gdshader plane,
## Boost Gates, Wooden Jump Ramps, Checkpoints, and floating Power-up Boxes!

signal checkpoint_crossed(vehicle: SeaVehicle, cp_index: int)
signal boost_gate_hit(vehicle: SeaVehicle)
signal ramp_launched(vehicle: SeaVehicle)

var track_name: String = "Track 03: Coral Harbor"
var total_laps: int = 3
var waypoints: Array[Vector3] = []
var waypoint_forwards: Array[Vector3] = []
var checkpoints: Array[Dictionary] = []
var start_slots: Array[Dictionary] = []
var boost_gates: Array[Dictionary] = []
var jump_ramps: Array[Dictionary] = []
var ocean_mat: ShaderMaterial


func _ready() -> void:
	var scene_res := load("res://assets/tracks/coral_harbor/coral_harbor_track.glb") as PackedScene
	if scene_res:
		var inst := scene_res.instantiate()
		inst.name = "CoralHarborModel"
		add_child(inst)
		PBRMaterialLibrary.apply_to_node(inst)
		_apply_sea_crystal_shaders(inst)

	_build_ocean_surface()
	_build_island_colliders()
	_load_json()
	_build_checkpoints()
	_build_boost_gates()
	_build_jump_ramps()


func _build_island_colliders() -> void:
	## Solid Jolt cylinder colliders matching every Coral Harbor island, lighthouse & shipwreck
	## (Blender X,Y -> Godot X,-Y) so boats physically slide around land with ZERO clipping!
	var col_root := StaticBody3D.new()
	col_root.name = "SeaBoundaryColliders"
	add_child(col_root)

	var cylinders := [
		{"pos": Vector3(-138, 4, 58), "r": 43.0, "h": 18.0},    # Island_HarborShore
		{"pos": Vector3(-52, 4, 10), "r": 25.0, "h": 18.0},     # Island_LagoonCenter
		{"pos": Vector3(-110, 4, -96), "r": 29.0, "h": 24.0},   # Island_LagoonNorth
		{"pos": Vector3(108, 4, -74), "r": 28.0, "h": 28.0},    # Island_SeaCaveNorth
		{"pos": Vector3(-18, 4, 126), "r": 24.0, "h": 18.0},    # Island_CoralReefSouth
		{"pos": Vector3(-88, 12, 98), "r": 6.5, "h": 28.0},     # Lighthouse
		{"pos": Vector3(12, 3, 56), "r": 9.5, "h": 10.0},       # Sunken Shipwreck center
	]
	for spec in cylinders:
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = spec["r"]
		cyl.height = spec["h"]
		cs.shape = cyl
		cs.position = spec["pos"]
		col_root.add_child(cs)


func _apply_sea_crystal_shaders(root_node: Node) -> void:
	var crys_shader := load("res://assets/shaders/fractal_lighting_crystal.gdshader") as Shader
	if crys_shader == null:
		return
	var cm := ShaderMaterial.new()
	cm.shader = crys_shader
	cm.set_shader_parameter("base_color", Color(0.12, 0.88, 0.96))
	cm.set_shader_parameter("emission_strength", 2.0)
	var stack := [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mi := n as MeshInstance3D
			for i in range(mi.mesh.get_surface_count()):
				var m := mi.get_active_material(i)
				if m != null and m.resource_name == "M_SeaCaveGlow":
					mi.set_surface_override_material(i, cm)
		for c in n.get_children():
			stack.append(c)


func _build_ocean_surface() -> void:
	# Submerged golden sandy seabed beneath translucent water -> real depth buffer & caustic streaks!
	var seabed := MeshInstance3D.new()
	seabed.name = "CoralHarbor_Seabed"
	var smesh := PlaneMesh.new()
	smesh.size = Vector2(620.0, 620.0)
	seabed.mesh = smesh
	seabed.position = Vector3(0.0, -4.2, 0.0)
	var smat := PBRMaterialLibrary.get_material("M_SeaSand")
	if smat:
		seabed.material_override = smat
	add_child(seabed)

	var ocean := MeshInstance3D.new()
	ocean.name = "CoralHarbor_Ocean"
	var pm := PlaneMesh.new()
	pm.size = Vector2(620.0, 620.0)
	pm.subdivide_width = 112
	pm.subdivide_depth = 112
	ocean.mesh = pm
	var shader := load("res://assets/shaders/ocean_waves.gdshader") as Shader
	if shader != null:
		ocean_mat = ShaderMaterial.new()
		ocean_mat.shader = shader
		ocean.material_override = ocean_mat
	add_child(ocean)


func set_wave_time(t: float) -> void:
	if ocean_mat != null:
		ocean_mat.set_shader_parameter("wave_time", t)


func _load_json() -> void:
	var path := "res://tracks/coral_harbor/sea_waypoints.json"
	if not FileAccess.file_exists(path):
		push_error("SeaTrack: Missing %s" % path)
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
			"fwd": Vector3(cp["fwd"][0], cp["fwd"][1], cp["fwd"][2]).normalized(),
			"width": float(cp.get("width", 32.0)),
		})
	for s in parsed.get("start_slots", []):
		start_slots.append({
			"pos": Vector3(s["pos"][0], s["pos"][1], s["pos"][2]),
			"fwd": Vector3(s["fwd"][0], s["fwd"][1], s["fwd"][2]).normalized(),
		})
	for g in parsed.get("boost_gates", []):
		boost_gates.append({
			"pos": Vector3(g["pos"][0], g["pos"][1], g["pos"][2]),
			"fwd": Vector3(g["fwd"][0], g["fwd"][1], g["fwd"][2]).normalized(),
			"radius": float(g.get("radius", 11.5)),
		})
	for r in parsed.get("jump_ramps", []):
		jump_ramps.append({
			"pos": Vector3(r["pos"][0], r["pos"][1], r["pos"][2]),
			"fwd": Vector3(r["fwd"][0], r["fwd"][1], r["fwd"][2]).normalized(),
		})


func _build_checkpoints() -> void:
	var cont := Node3D.new()
	cont.name = "SeaCheckpoints"
	add_child(cont)
	for cp in checkpoints:
		var area := Area3D.new()
		var idx: int = cp["index"]
		area.position = cp["pos"] + Vector3(0.0, 4.0, 0.0)
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(float(cp["width"]), 12.0, 10.0)
		col.shape = box
		area.add_child(col)
		cont.add_child(area)
		var fwd: Vector3 = cp["fwd"]
		if fwd.length_squared() > 0.001:
			area.look_at(area.global_position + fwd, Vector3.UP)
		area.body_entered.connect(func(body: Node3D):
			if body is SeaVehicle:
				checkpoint_crossed.emit(body as SeaVehicle, idx)
		)


func _build_boost_gates() -> void:
	var cont := Node3D.new()
	cont.name = "SeaBoostGates"
	add_child(cont)
	for g in boost_gates:
		var area := Area3D.new()
		area.position = g["pos"]
		var col := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = g["radius"]
		col.shape = sph
		area.add_child(col)
		cont.add_child(area)
		var gfwd: Vector3 = g["fwd"]
		area.body_entered.connect(func(body: Node3D):
			if body is SeaVehicle:
				(body as SeaVehicle).apply_boost(1.42, 1.55, Vector3.ZERO, gfwd)
				boost_gate_hit.emit(body as SeaVehicle)
		)


func _build_jump_ramps() -> void:
	var cont := Node3D.new()
	cont.name = "SeaJumpRamps"
	add_child(cont)
	for r in jump_ramps:
		var area := Area3D.new()
		area.position = r["pos"]
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(11.0, 5.0, 12.0)
		col.shape = box
		area.add_child(col)
		cont.add_child(area)
		var rfwd: Vector3 = r["fwd"]
		area.body_entered.connect(func(body: Node3D):
			if body is SeaVehicle:
				(body as SeaVehicle).apply_boost(1.36, 1.2, Vector3(0.0, 16.5, 0.0), rfwd)
				ramp_launched.emit(body as SeaVehicle)
		)


func get_start_slot(i: int) -> Dictionary:
	return start_slots[i % start_slots.size()] if not start_slots.is_empty() else {"pos": Vector3(-76, 1, 58), "fwd": Vector3.FORWARD}


func get_nearest_pose(pos: Vector3) -> Dictionary:
	var best_i := 0
	var best_d := INF
	for i in range(waypoints.size()):
		var d := pos.distance_squared_to(waypoints[i])
		if d < best_d:
			best_d = d
			best_i = i
	return {"pos": waypoints[best_i] + Vector3(0.0, 1.0, 0.0), "fwd": waypoint_forwards[best_i]}
