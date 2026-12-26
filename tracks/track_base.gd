class_name TrackBase
extends Node3D

## Loads the Blender-exported Sand Valley track GLB and dense 154-point track_waypoints.json.
## Provides:
## - Checkpoint & Boost Pad Area3D triggers
## - Exact nearest-road-pose lookup (for smart local respawn, NEVER resetting back to Start!)
## - Off-track detection across main road + all 3 shortcuts

signal checkpoint_crossed(vehicle: VehicleBase, cp_index: int)
signal boost_pad_hit(vehicle: VehicleBase, power: float, forward: Vector3)

@export var track_glb_path: String = "res://assets/tracks/sand_valley/sand_valley_track.glb"
@export var waypoints_json_path: String = "res://tracks/sand_valley/track_waypoints.json"

var track_name: String = "Track 01: Sand Valley"
var total_laps: int = 3
var waypoints: Array[Vector3] = []
var waypoint_forwards: Array[Vector3] = []
var checkpoints: Array[Dictionary] = []
var start_slots: Array[Dictionary] = []
var boost_pads: Array[Dictionary] = []
var shortcuts: Dictionary = {}
var _all_drivable_pts: Array[Vector3] = []


func _ready() -> void:
	_load_track_mesh()
	_load_waypoints_json()
	_build_checkpoint_triggers()
	_build_boost_triggers()


func _load_track_mesh() -> void:
	if get_node_or_null("TrackModel") != null:
		return
	var scene_res := load(track_glb_path) as PackedScene
	if scene_res == null:
		push_error("TrackBase: Failed to load track GLB at %s" % track_glb_path)
		return
	var inst := scene_res.instantiate()
	inst.name = "TrackModel"
	add_child(inst)
	PBRMaterialLibrary.apply_to_node(inst)
	_apply_fractal_oasis_water(inst)
	_apply_parallax_road(inst)


func _apply_parallax_road(track_root: Node) -> void:
	var shader := load("res://assets/shaders/parallax_road.gdshader") as Shader
	if shader == null:
		return
	var sm := ShaderMaterial.new()
	sm.shader = shader
	sm.set_shader_parameter("albedo_tex", load("res://assets/materials/textures/sand_road_albedo.png"))
	sm.set_shader_parameter("normal_tex", load("res://assets/materials/textures/sand_road_normal.png"))
	sm.set_shader_parameter("rough_tex", load("res://assets/materials/textures/sand_road_roughness.png"))
	sm.set_shader_parameter("height_tex", load("res://assets/materials/textures/sand_road_height.png"))
	var stack := [track_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				for i in range(mi.mesh.get_surface_count()):
					var m := mi.get_active_material(i)
					if m != null and m.resource_name == "M_SandRoad":
						mi.set_surface_override_material(i, sm)
		for c in n.get_children():
			stack.append(c)


func _apply_fractal_oasis_water(track_root: Node) -> void:
	var water_mesh := track_root.find_child("Oasis_Water", true, false) as MeshInstance3D
	if water_mesh == null:
		return
	var shader := load("res://assets/shaders/fractal_lighting_water.gdshader") as Shader
	if shader == null:
		return
	var sm := ShaderMaterial.new()
	sm.shader = shader
	water_mesh.material_override = sm


func _load_waypoints_json() -> void:
	if not FileAccess.file_exists(waypoints_json_path):
		push_error("TrackBase: Missing waypoints JSON at %s" % waypoints_json_path)
		return
	var text := FileAccess.get_file_as_string(waypoints_json_path)
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("TrackBase: Invalid JSON in %s" % waypoints_json_path)
		return

	track_name = str(parsed.get("track_name", track_name))
	total_laps = int(parsed.get("laps", 3))

	waypoints.clear()
	_all_drivable_pts.clear()
	for p in parsed.get("waypoints", []):
		var v := _arr_to_vec3(p)
		waypoints.append(v)
		_all_drivable_pts.append(v)

	waypoint_forwards.clear()
	for f in parsed.get("waypoint_forwards", []):
		waypoint_forwards.append(_arr_to_vec3(f).normalized())
	if waypoint_forwards.size() != waypoints.size() and waypoints.size() >= 2:
		waypoint_forwards.clear()
		for i in range(waypoints.size()):
			var d := waypoints[(i + 1) % waypoints.size()] - waypoints[i]
			d.y = 0.0
			waypoint_forwards.append(d.normalized() if d.length_squared() > 0.001 else Vector3.FORWARD)

	checkpoints.clear()
	for cp in parsed.get("checkpoints", []):
		checkpoints.append({
			"index": int(cp["index"]),
			"pos": _arr_to_vec3(cp["pos"]),
			"fwd": _arr_to_vec3(cp["fwd"]).normalized(),
			"width": float(cp.get("width", 22.0)),
		})

	start_slots.clear()
	for s in parsed.get("start_slots", []):
		start_slots.append({
			"pos": _arr_to_vec3(s["pos"]),
			"fwd": _arr_to_vec3(s["fwd"]).normalized(),
		})

	boost_pads.clear()
	for b in parsed.get("boost_pads", []):
		boost_pads.append({
			"pos": _arr_to_vec3(b["pos"]),
			"fwd": _arr_to_vec3(b["fwd"]).normalized(),
			"power": float(b.get("power", 1.38)),
		})

	shortcuts.clear()
	var sc_dict: Dictionary = parsed.get("shortcuts", {})
	for key in sc_dict.keys():
		var pts: Array[Vector3] = []
		for p in sc_dict[key]:
			var v := _arr_to_vec3(p)
			pts.append(v)
			_all_drivable_pts.append(v)
		shortcuts[key] = pts


func _build_checkpoint_triggers() -> void:
	var container := Node3D.new()
	container.name = "Checkpoints"
	add_child(container)

	for cp in checkpoints:
		var area := Area3D.new()
		var idx: int = cp["index"]
		area.name = "CP_%02d" % idx
		area.monitoring = true
		area.monitorable = false
		area.position = cp["pos"] + Vector3(0.0, 4.0, 0.0)

		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(float(cp["width"]), 10.0, 7.0)
		col.shape = box
		area.add_child(col)
		container.add_child(area)

		var fwd: Vector3 = cp["fwd"]
		var flat_fwd := Vector3(fwd.x, 0.0, fwd.z)
		if flat_fwd.length_squared() > 0.001:
			area.look_at(area.global_position + flat_fwd.normalized(), Vector3.UP)

		area.body_entered.connect(func(body: Node3D):
			if body is VehicleBase:
				checkpoint_crossed.emit(body as VehicleBase, idx)
		)


func _build_boost_triggers() -> void:
	var container := Node3D.new()
	container.name = "BoostPads"
	add_child(container)

	for i in range(boost_pads.size()):
		var bp: Dictionary = boost_pads[i]
		var area := Area3D.new()
		area.name = "Boost_%02d" % i
		area.monitoring = true
		area.monitorable = false
		area.position = bp["pos"] + Vector3(0.0, 1.3, 0.0)

		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(6.4, 3.0, 10.0)
		col.shape = box
		area.add_child(col)
		container.add_child(area)

		var fwd: Vector3 = bp["fwd"]
		var flat_fwd := Vector3(fwd.x, 0.0, fwd.z)
		if flat_fwd.length_squared() > 0.001:
			area.look_at(area.global_position + flat_fwd.normalized(), Vector3.UP)

		var pwr: float = bp["power"]
		area.body_entered.connect(func(body: Node3D):
			if body is VehicleBase:
				var pad_dir := Vector3(fwd.x, 0.0, fwd.z)
				pad_dir = pad_dir.normalized() if pad_dir.length_squared() > 0.001 else Vector3.FORWARD
				var launch := Vector3.ZERO
				if pwr >= 1.9:
					# Clean ballistic jump arc across the ~55m Oasis Lagoon along the ramp direction!
					launch = Vector3(fwd.normalized().x * 46.0, 19.5, fwd.normalized().z * 46.0)
				(body as VehicleBase).apply_boost(pwr, 1.45, launch, pad_dir)
				boost_pad_hit.emit(body as VehicleBase, pwr, pad_dir)
		)


func is_off_track(pos: Vector3) -> bool:
	## True when vehicle fell below the road surface or wandered >12.5m away from all roads/shortcuts.
	if _all_drivable_pts.is_empty():
		return pos.y < -6.0
	var best_h2 := INF
	var best_y := 0.0
	for p in _all_drivable_pts:
		var dx := pos.x - p.x
		var dz := pos.z - p.z
		var h2 := dx * dx + dz * dz
		# Slightly prefer points at similar elevation (handles overpass vs lower road cleanly!)
		var y_pen := absf(pos.y - p.y) * 2.2
		var score := h2 + y_pen * y_pen
		if score < best_h2:
			best_h2 = score
			best_y = p.y
	# Compute actual horizontal distance to closest drivable point
	var min_horiz := INF
	for p in _all_drivable_pts:
		var hd := Vector2(pos.x - p.x, pos.z - p.z).length()
		if hd < min_horiz:
			min_horiz = hd
	return min_horiz > 13.0 or pos.y < best_y - 1.9


func get_nearest_road_pose(pos: Vector3) -> Dictionary:
	## Returns the exact nearest valid centerline spot & direction on the main road,
	## so respawning puts you RIGHT back on the track where you fell — never back at Start!
	if waypoints.is_empty():
		return {"pos": Vector3(0, 1, 0), "fwd": Vector3.FORWARD, "wp_index": 0}
	var best_i := 0
	var best_score := INF
	for i in range(waypoints.size()):
		var p := waypoints[i]
		var dx := pos.x - p.x
		var dz := pos.z - p.z
		var dy := (pos.y - p.y) * 1.6
		var s := dx * dx + dz * dz + dy * dy
		if s < best_score:
			best_score = s
			best_i = i
	return {
		"pos": waypoints[best_i] + Vector3(0.0, 0.9, 0.0),
		"fwd": waypoint_forwards[best_i],
		"wp_index": best_i,
	}


func get_checkpoint_count() -> int:
	return checkpoints.size()


func get_checkpoint_position(cp_index: int) -> Vector3:
	if checkpoints.is_empty():
		return Vector3.ZERO
	return checkpoints[cp_index % checkpoints.size()]["pos"]


func get_start_slot(index: int) -> Dictionary:
	if start_slots.is_empty():
		return {"pos": Vector3(0, 1, index * 4.0), "fwd": Vector3.FORWARD}
	return start_slots[index % start_slots.size()]


static func _arr_to_vec3(arr: Array) -> Vector3:
	return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
