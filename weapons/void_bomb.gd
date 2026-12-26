class_name VoidBomb
extends Area3D

## Fast throwable glowing Void Energy Orb thrown forward at rivals ahead!
## Uses statically cached meshes, shapes, and materials so throwing causes ZERO frame hitch.

signal impacted(bomb: VoidBomb, victim: RacerController, blocked: bool)

var owner_racer: RacerController
var velocity: Vector3 = Vector3.ZERO
var lifetime: float = 4.0
var _arm_timer: float = 0.16

static var _shape: SphereShape3D
static var _orb_mesh: SphereMesh
static var _ring_mesh: TorusMesh
static var _orb_mat: StandardMaterial3D
static var _ring_mat: StandardMaterial3D


static func ensure_cache() -> void:
	if _shape != null:
		return
	_shape = SphereShape3D.new()
	_shape.radius = 1.6

	_orb_mesh = SphereMesh.new()
	_orb_mesh.radius = 0.68
	_orb_mesh.height = 1.36
	_orb_mesh.radial_segments = 12
	_orb_mesh.rings = 8

	_ring_mesh = TorusMesh.new()
	_ring_mesh.inner_radius = 0.78
	_ring_mesh.outer_radius = 0.92
	_ring_mesh.rings = 16
	_ring_mesh.ring_segments = 8

	_orb_mat = StandardMaterial3D.new()
	_orb_mat.albedo_color = Color(0.78, 0.25, 1.0)
	_orb_mat.emission_enabled = true
	_orb_mat.emission = Color(0.85, 0.30, 1.0)
	_orb_mat.emission_energy_multiplier = 3.2
	_orb_mat.roughness = 0.25

	_ring_mat = StandardMaterial3D.new()
	_ring_mat.albedo_color = Color(0.28, 0.95, 1.0)
	_ring_mat.emission_enabled = true
	_ring_mat.emission = Color(0.28, 0.95, 1.0)
	_ring_mat.emission_energy_multiplier = 2.6
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


func setup(p_owner: RacerController, start_pos: Vector3, throw_dir: Vector3, inherit_speed: float = 0.0) -> void:
	owner_racer = p_owner
	global_position = start_pos
	var flat := Vector3(throw_dir.x, 0.0, throw_dir.z)
	flat = flat.normalized() if flat.length_squared() > 0.001 else Vector3.FORWARD
	var spd := maxf(54.0, inherit_speed + 24.0)
	velocity = flat * spd + Vector3(0.0, 5.5, 0.0)


func _ready() -> void:
	ensure_cache()
	monitoring = true
	monitorable = false

	var col := CollisionShape3D.new()
	col.shape = _shape
	add_child(col)

	var orb := MeshInstance3D.new()
	orb.mesh = _orb_mesh
	orb.material_override = _orb_mat
	add_child(orb)

	var ring := MeshInstance3D.new()
	ring.mesh = _ring_mesh
	ring.material_override = _ring_mat
	add_child(ring)

	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	lifetime -= delta
	if _arm_timer > 0.0:
		_arm_timer -= delta
	if lifetime <= 0.0:
		queue_free()
		return

	velocity.y -= 20.0 * delta
	global_position += velocity * delta
	rotation.y += delta * 9.0
	rotation.x += delta * 6.0

	if global_position.y < 0.75:
		global_position.y = 0.75
		velocity.y = absf(velocity.y) * 0.55


func _on_body_entered(body: Node3D) -> void:
	if _arm_timer > 0.0 or not (body is VehicleBase):
		return
	var veh := body as VehicleBase
	if owner_racer != null and veh == owner_racer.vehicle:
		return
	var victim := veh.get_parent() as RacerController
	if victim == null:
		queue_free()
		return
	var blocked := victim.receive_hit("VOID BOMB")
	impacted.emit(self, victim, blocked)
	queue_free()
