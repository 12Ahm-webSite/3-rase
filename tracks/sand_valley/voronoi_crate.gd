class_name VoronoiCrate
extends Area3D

## Destructible stylized arcade crate with Voronoi Fracture shatter physics!
## Splits into 8 angular wedge/shard cells that burst outward on vehicle impact,
## rotate under gravity, shrink away, and restore cleanly on race restart.

signal shattered(crate: VoronoiCrate, hitter: VehicleBase)

var _intact_mesh: MeshInstance3D
var _is_broken: bool = false
var _shards: Array[Dictionary] = []
var _shard_root: Node3D
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	monitoring = true
	monitorable = false

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.9, 1.9, 1.9)
	col.shape = box
	col.position = Vector3(0.0, 0.95, 0.0)
	add_child(col)

	_intact_mesh = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.55, 1.55, 1.55)
	_intact_mesh.mesh = bm
	_intact_mesh.position = Vector3(0.0, 0.85, 0.0)
	_intact_mesh.material_override = PBRMaterialLibrary.get_material("M_JumpRamp")
	add_child(_intact_mesh)

	_shard_root = Node3D.new()
	_shard_root.name = "VoronoiShards"
	add_child(_shard_root)

	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if _is_broken or not (body is VehicleBase):
		return
	shatter((body as VehicleBase).velocity)
	shattered.emit(self, body as VehicleBase)


func shatter(impact_vel: Vector3) -> void:
	if _is_broken:
		return
	_is_broken = true
	_intact_mesh.visible = false
	_clear_shards()

	# 8 Voronoi-style angular octant shard cells radiated from an offset crack center
	var crack_center := Vector3(_rng.randf_range(-0.25, 0.25), 0.85 + _rng.randf_range(-0.2, 0.2), _rng.randf_range(-0.25, 0.25))
	var shard_mat := PBRMaterialLibrary.get_material("M_CanyonRock")
	for ox in [-1.0, 1.0]:
		for oy in [-1.0, 1.0]:
			for oz in [-1.0, 1.0]:
				var dir := Vector3(ox, oy, oz).normalized()
				var shard := MeshInstance3D.new()
				var pm := PrismMesh.new()
				pm.size = Vector3(
					_rng.randf_range(0.55, 0.92),
					_rng.randf_range(0.55, 0.92),
					_rng.randf_range(0.45, 0.82)
				)
				pm.left_to_right = _rng.randf_range(0.2, 0.8)
				shard.mesh = pm
				shard.material_override = shard_mat
				shard.position = crack_center + dir * 0.42
				shard.rotation = Vector3(_rng.randf_range(0, TAU), _rng.randf_range(0, TAU), _rng.randf_range(0, TAU))
				_shard_root.add_child(shard)

				var burst := dir * _rng.randf_range(7.0, 14.0) + Vector3(0.0, _rng.randf_range(5.0, 9.5), 0.0)
				burst += impact_vel * 0.35
				var spin := Vector3(_rng.randf_range(-9.0, 9.0), _rng.randf_range(-9.0, 9.0), _rng.randf_range(-9.0, 9.0))
				_shards.append({"node": shard, "vel": burst, "spin": spin, "life": 1.6})


func reset_crate() -> void:
	_is_broken = false
	_intact_mesh.visible = true
	_clear_shards()


func _clear_shards() -> void:
	for s in _shards:
		var n: Node = s["node"]
		if is_instance_valid(n):
			n.queue_free()
	_shards.clear()


func _process(delta: float) -> void:
	if _shards.is_empty():
		return
	var alive: Array[Dictionary] = []
	for s in _shards:
		var n: MeshInstance3D = s["node"]
		var life: float = s["life"] - delta
		if life <= 0.0 or not is_instance_valid(n):
			if is_instance_valid(n):
				n.queue_free()
			continue
		var vel: Vector3 = s["vel"]
		vel.y -= 24.0 * delta
		n.position += vel * delta
		if n.position.y < 0.15:
			n.position.y = 0.15
			vel.y *= -0.35
			vel.x *= 0.72
			vel.z *= 0.72
		n.rotation += (s["spin"] as Vector3) * delta
		n.scale = Vector3.ONE * clampf(life / 0.55, 0.01, 1.0)
		s["vel"] = vel
		s["life"] = life
		alive.append(s)
	_shards = alive
