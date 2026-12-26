class_name OilTrap
extends Area3D

## Stylized glowing cosmic hazard trap with statically cached meshes & materials (zero spawn hitch!).

signal triggered(trap: OilTrap, victim: RacerController, blocked: bool)

var owner_racer: RacerController
var lifetime: float = 18.0
var _arm_timer: float = 0.55

static var _shape: CylinderShape3D
static var _disc_mesh: CylinderMesh
static var _disc_mat: StandardMaterial3D


static func ensure_cache() -> void:
	if _shape != null:
		return
	_shape = CylinderShape3D.new()
	_shape.radius = 2.0
	_shape.height = 1.2

	_disc_mesh = CylinderMesh.new()
	_disc_mesh.top_radius = 1.8
	_disc_mesh.bottom_radius = 2.0
	_disc_mesh.height = 0.16
	_disc_mesh.radial_segments = 14

	_disc_mat = StandardMaterial3D.new()
	_disc_mat.albedo_color = Color(0.16, 0.08, 0.24, 0.92)
	_disc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_disc_mat.emission_enabled = true
	_disc_mat.emission = Color(0.95, 0.52, 0.12)
	_disc_mat.emission_energy_multiplier = 1.6
	_disc_mat.roughness = 0.15


func setup(p_owner: RacerController, drop_pos: Vector3) -> void:
	owner_racer = p_owner
	global_position = drop_pos


func _ready() -> void:
	ensure_cache()
	monitoring = true
	monitorable = false

	var col := CollisionShape3D.new()
	col.shape = _shape
	col.position = Vector3(0.0, 0.5, 0.0)
	add_child(col)

	var disc := MeshInstance3D.new()
	disc.mesh = _disc_mesh
	disc.position = Vector3(0.0, 0.12, 0.0)
	disc.material_override = _disc_mat
	add_child(disc)

	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	lifetime -= delta
	if _arm_timer > 0.0:
		_arm_timer -= delta
	if lifetime <= 0.0:
		queue_free()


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
	var blocked := victim.receive_hit("TRAP")
	triggered.emit(self, victim, blocked)
	queue_free()
