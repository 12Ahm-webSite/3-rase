class_name PowerupBox
extends Area3D

## Floating, rotating stylized arcade item box that grants a random weapon/power-up
## and respawns cleanly after a short cooldown.

signal picked_up(box: PowerupBox, vehicle: VehicleBase)

@export var respawn_time: float = 5.0

var _visual: MeshInstance3D
var _ring: MeshInstance3D
var _available: bool = true
var _respawn_timer: float = 0.0
var _base_y: float = 0.0
var _phase: float = 0.0


func _ready() -> void:
	_phase = randf() * TAU
	_base_y = position.y
	monitoring = true
	monitorable = false

	var col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.65
	col.shape = sphere
	col.position = Vector3(0.0, 1.4, 0.0)
	add_child(col)

	_visual = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.45, 1.45, 1.45)
	_visual.mesh = bm
	_visual.position = Vector3(0.0, 1.4, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.18, 0.84, 1.0, 0.90)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.28, 0.72, 1.0)
	mat.emission_energy_multiplier = 2.0
	mat.clearcoat_enabled = true
	mat.roughness = 0.15
	_visual.material_override = mat
	add_child(_visual)

	_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.95
	tm.outer_radius = 1.12
	_ring.mesh = tm
	_ring.position = Vector3(0.0, 1.4, 0.0)
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(1.0, 0.84, 0.22)
	rmat.emission_enabled = true
	rmat.emission = Color(1.0, 0.76, 0.14)
	rmat.emission_energy_multiplier = 1.8
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring.material_override = rmat
	add_child(_ring)

	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if not _available or not (body is VehicleBase):
		return
	_available = false
	_respawn_timer = respawn_time
	_visual.visible = false
	_ring.visible = false
	picked_up.emit(self, body as VehicleBase)


func reset_box() -> void:
	_available = true
	_respawn_timer = 0.0
	if _visual:
		_visual.visible = true
	if _ring:
		_ring.visible = true


func _process(delta: float) -> void:
	if not _available:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			reset_box()
		return
	_phase += delta * 2.4
	var bob := 1.45 + sin(_phase) * 0.28
	if _visual:
		_visual.position.y = bob
		_visual.rotation.y += delta * 1.9
		_visual.rotation.x += delta * 0.9
	if _ring:
		_ring.position.y = bob
		_ring.rotation.y -= delta * 2.6
		_ring.rotation.z = sin(_phase * 0.7) * 0.4
