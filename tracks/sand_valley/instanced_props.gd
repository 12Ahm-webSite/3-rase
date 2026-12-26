class_name InstancedDesertProps
extends Node3D

## GPU Instancing (MultiMeshInstance3D) renders hundreds of stylized canyon rocks
## and desert cacti/shrubs across Sand Valley in only 2 draw calls (Mobile-friendly!).

@export var rock_count: int = 180
@export var shrub_count: int = 120


func populate(track: TrackBase) -> void:
	if track == null or track.waypoints.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026

	var road_pts: Array[Vector3] = []
	for p in track.waypoints:
		road_pts.append(p)
	for key in track.shortcuts.keys():
		for p in track.shortcuts[key]:
			road_pts.append(p)

	# 1. GPU-instanced low-poly sandstone rocks & boulders
	var rock_mm := MultiMesh.new()
	rock_mm.transform_format = MultiMesh.TRANSFORM_3D
	rock_mm.instance_count = rock_count
	var rock_mesh := SphereMesh.new()
	rock_mesh.radial_segments = 6
	rock_mesh.rings = 3
	rock_mesh.radius = 1.0
	rock_mesh.height = 1.5
	rock_mesh.material = PBRMaterialLibrary.get_material("M_CanyonRock")
	rock_mm.mesh = rock_mesh

	var placed := 0
	var attempts := 0
	while placed < rock_count and attempts < 2000:
		attempts += 1
		var x := rng.randf_range(-230.0, 230.0)
		var z := rng.randf_range(-195.0, 185.0)
		if _near_road(x, z, road_pts, 13.5):
			continue
		var s := rng.randf_range(1.2, 4.4)
		var basis := Basis.from_euler(Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(0, TAU), rng.randf_range(-0.2, 0.2)))
		basis = basis.scaled(Vector3(s * rng.randf_range(0.8, 1.3), s * rng.randf_range(0.55, 1.1), s * rng.randf_range(0.8, 1.3)))
		rock_mm.set_instance_transform(placed, Transform3D(basis, Vector3(x, -2.0 + s * 0.25, z)))
		placed += 1
	rock_mm.visible_instance_count = placed

	var rock_mmi := MultiMeshInstance3D.new()
	rock_mmi.name = "GPUInstanced_Rocks"
	rock_mmi.multimesh = rock_mm
	add_child(rock_mmi)

	# 2. GPU-instanced stylized desert shrubs / cacti tufts
	var shrub_mm := MultiMesh.new()
	shrub_mm.transform_format = MultiMesh.TRANSFORM_3D
	shrub_mm.instance_count = shrub_count
	var shrub_mesh := CylinderMesh.new()
	shrub_mesh.radial_segments = 6
	shrub_mesh.top_radius = 0.22
	shrub_mesh.bottom_radius = 0.42
	shrub_mesh.height = 1.6
	shrub_mesh.material = PBRMaterialLibrary.get_material("M_OasisGrass")
	shrub_mm.mesh = shrub_mesh

	placed = 0
	attempts = 0
	while placed < shrub_count and attempts < 1800:
		attempts += 1
		var x := rng.randf_range(-210.0, 210.0)
		var z := rng.randf_range(-175.0, 165.0)
		if _near_road(x, z, road_pts, 11.8):
			continue
		var s := rng.randf_range(0.8, 2.1)
		var basis := Basis.from_euler(Vector3(rng.randf_range(-0.1, 0.1), rng.randf_range(0, TAU), rng.randf_range(-0.1, 0.1)))
		basis = basis.scaled(Vector3(s, s * rng.randf_range(0.9, 1.7), s))
		shrub_mm.set_instance_transform(placed, Transform3D(basis, Vector3(x, -1.7 + s * 0.6, z)))
		placed += 1
	shrub_mm.visible_instance_count = placed

	var shrub_mmi := MultiMeshInstance3D.new()
	shrub_mmi.name = "GPUInstanced_Shrubs"
	shrub_mmi.multimesh = shrub_mm
	add_child(shrub_mmi)


static func _near_road(x: float, z: float, pts: Array[Vector3], min_dist: float) -> bool:
	var md2 := min_dist * min_dist
	for i in range(0, pts.size(), 2):
		var dx := x - pts[i].x
		var dz := z - pts[i].z
		if dx * dx + dz * dz < md2:
			return true
	return false
