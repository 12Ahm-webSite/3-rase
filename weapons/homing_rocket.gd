class_name HomingRocket
extends Area3D

## Stylized glowing homing missile with statically cached meshes & materials (zero spawn hitch!).

signal impacted(rocket: HomingRocket, victim: RacerController, blocked: bool)

var owner_racer: RacerController
var target_racer: RacerController
var speed: float = 64.0
var turn_rate: float = 4.6
var lifetime: float = 5.0
var direction: Vector3 = Vector3.FORWARD
var _arm_timer: float = 0.20

static var _shape: SphereShape3D
static var _body_mesh: CylinderMesh
static var _tail_mesh: CylinderMesh
static var _body_mat: StandardMaterial3D
static var _tail_mat: Material


static func ensure_cache() -> void:
	if _shape != null:
		return
	_shape = SphereShape3D.new()
	_shape.radius = 1.45

	_body_mesh = CylinderMesh.new()
	_body_mesh.top_radius = 0.05
	_body_mesh.bottom_radius = 0.34
	_body_mesh.height = 1.65
	_body_mesh.radial_segments = 10

	_tail_mesh = CylinderMesh.new()
	_tail_mesh.top_radius = 0.02
	_tail_mesh.bottom_radius = 0.32
	_tail_mesh.height = 1.85
	_tail_mesh.radial_segments = 10
	_tail_mesh.rings = 5

	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = Color(1.0, 0.30, 0.14)
	_body_mat.emission_enabled = true
	_body_mat.emission = Color(1.0, 0.42, 0.10)
	_body_mat.emission_energy_multiplier = 2.6

	var fire_shader := load("res://assets/shaders/realistic_fire.gdshader") as Shader
	if fire_shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = fire_shader
		sm.set_shader_parameter("speed", 9.0)
		sm.set_shader_parameter("intensity", 3.2)
		_tail_mat = sm
	else:
		var fallback := StandardMaterial3D.new()
		fallback.albedo_color = Color(1.0, 0.85, 0.22)
		fallback.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_tail_mat = fallback


func setup(p_owner: RacerController, p_target: RacerController, start_pos: Vector3, start_dir: Vector3) -> void:
	owner_racer = p_owner
	target_racer = p_target
	global_position = start_pos
	var flat := Vector3(start_dir.x, 0.0, start_dir.z)
	direction = flat.normalized() if flat.length_squared() > 0.001 else Vector3.FORWARD
	look_at(global_position + direction, Vector3.UP)


func _ready() -> void:
	ensure_cache()
	monitoring = true
	monitorable = false

	var col := CollisionShape3D.new()
	col.shape = _shape
	add_child(col)

	var body := MeshInstance3D.new()
	body.mesh = _body_mesh
	body.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	body.material_override = _body_mat
	add_child(body)

	var tail := MeshInstance3D.new()
	tail.mesh = _tail_mesh
	tail.position = Vector3(0.0, 0.0, 1.65)
	tail.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	tail.material_override = _tail_mat
	add_child(tail)

	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	lifetime -= delta
	if _arm_timer > 0.0:
		_arm_timer -= delta
	if lifetime <= 0.0:
		queue_free()
		return

	if target_racer != null and is_instance_valid(target_racer) and target_racer.vehicle != null:
		var target_pos := target_racer.vehicle.global_position + Vector3(0.0, 1.0, 0.0)
		var to_target := target_pos - global_position
		if to_target.length_squared() > 0.25:
			var desired := to_target.normalized()
			direction = direction.slerp(desired, clampf(turn_rate * delta, 0.0, 1.0)).normalized()
			look_at(global_position + direction, Vector3.UP)

	global_position += direction * speed * delta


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
	var blocked := victim.receive_hit("ROCKET")
	impacted.emit(self, victim, blocked)
	queue_free()
