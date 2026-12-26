class_name VoidLordDriver
extends Node3D

## Mounts void_lord.glb in a seated driving pose with analytical Inverse Kinematics (IK)
## so both gloved hands dynamically track the rotating steering-wheel rim targets,
## plus torso lean and head look-into-turn animation.

var _model: Node3D
var _torso: Node3D
var _head: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _steer_smooth: float = 0.0
var _wheel_center := Vector3(0.0, 0.34, -0.32)
var _wheel_radius := 0.20
@export var wear_glossy_helmet: bool = false
@export var model_path: String = "res://assets/characters/void_lord/void_lord.glb"


func _ready() -> void:
	var scene_res := load(model_path) as PackedScene
	if scene_res == null:
		return
	_model = scene_res.instantiate()
	_model.name = "VoidLordModel"
	_model.position = Vector3(0.0, -0.50, 0.04)
	_model.scale = Vector3(0.88, 0.88, 0.88)
	add_child(_model)
	PBRMaterialLibrary.apply_to_node(_model)

	_torso = _model.find_child("Torso", true, false) as Node3D
	_head = _model.find_child("Head", true, false) as Node3D
	_arm_l = _model.find_child("Arm_L", true, false) as Node3D
	_arm_r = _model.find_child("Arm_R", true, false) as Node3D
	_leg_l = _model.find_child("Leg_L", true, false) as Node3D
	_leg_r = _model.find_child("Leg_R", true, false) as Node3D

	if wear_glossy_helmet:
		_attach_glossy_helmet()
	_apply_seated_pose()


func _attach_glossy_helmet() -> void:
	## Sleek glossy clearcoat racing helmet + dark visor contrasting the matte woven jacket!
	if _head == null:
		return
	var helmet := MeshInstance3D.new()
	helmet.name = "GlossyRacingHelmet"
	var hm := SphereMesh.new()
	hm.radius = 0.235
	hm.height = 0.44
	hm.radial_segments = 16
	hm.rings = 10
	helmet.mesh = hm
	helmet.position = Vector3(0.0, 0.17, 0.0)
	var hmat := StandardMaterial3D.new()
	hmat.albedo_color = Color(0.24, 0.14, 0.48)
	hmat.metallic = 0.55
	hmat.roughness = 0.08
	hmat.clearcoat_enabled = true
	hmat.clearcoat = 1.0
	hmat.clearcoat_roughness = 0.04
	helmet.material_override = hmat
	_head.add_child(helmet)

	var visor := MeshInstance3D.new()
	visor.name = "HelmetVisor"
	var vm := BoxMesh.new()
	vm.size = Vector3(0.32, 0.12, 0.18)
	visor.mesh = vm
	visor.position = Vector3(0.0, 0.17, -0.17)
	var vmat := StandardMaterial3D.new()
	vmat.albedo_color = Color(0.06, 0.85, 1.0)
	vmat.metallic = 0.85
	vmat.roughness = 0.05
	vmat.clearcoat_enabled = true
	vmat.clearcoat = 1.0
	visor.material_override = vmat
	_head.add_child(visor)


func _apply_seated_pose() -> void:
	if _leg_l:
		_leg_l.rotation = Vector3(1.28, 0.14, 0.0)
	if _leg_r:
		_leg_r.rotation = Vector3(1.28, -0.14, 0.0)
	_solve_arm_ik(_arm_l, Vector3(-_wheel_radius, 0.0, 0.0))
	_solve_arm_ik(_arm_r, Vector3(_wheel_radius, 0.0, 0.0))


func _solve_arm_ik(arm: Node3D, grip_offset: Vector3) -> void:
	## Aim-based analytical IK: computes exact shoulder basis so the gloved hand
	## (local -Y tip of the arm mesh) tracks the rotating steering-wheel grip point.
	if arm == null or _torso == null or not arm.is_inside_tree():
		return
	var target_world := to_global(_wheel_center + grip_offset)
	var shoulder_world := arm.global_position
	var to_target := target_world - shoulder_world
	if to_target.length_squared() < 0.0001:
		return
	var aim_down := to_target.normalized()
	var up_axis := -aim_down
	var ref_fwd := -global_transform.basis.z
	var right_axis := up_axis.cross(ref_fwd)
	if right_axis.length_squared() < 0.001:
		right_axis = global_transform.basis.x
	right_axis = right_axis.normalized()
	var back_axis := right_axis.cross(up_axis).normalized()
	var world_basis := Basis(right_axis, up_axis, back_axis)
	var parent_basis := (arm.get_parent() as Node3D).global_transform.basis
	arm.basis = (parent_basis.inverse() * world_basis).orthonormalized()


func set_tint_variant(vest_color: Color) -> void:
	if _model == null:
		return
	var torso_mesh := _torso as MeshInstance3D
	if torso_mesh == null or torso_mesh.mesh == null:
		return
	for i in range(torso_mesh.mesh.get_surface_count()):
		var mat := torso_mesh.get_active_material(i)
		if mat != null and mat.resource_name == "M_VL_VestPurple":
			var copy_mat := mat.duplicate() as StandardMaterial3D
			if copy_mat != null:
				copy_mat.albedo_color = vest_color
				torso_mesh.set_surface_override_material(i, copy_mat)
			break


func update_driving_anim(steer: float, delta: float) -> void:
	_steer_smooth = lerpf(_steer_smooth, steer, clampf(10.0 * delta, 0.0, 1.0))
	if _torso:
		_torso.rotation.z = -_steer_smooth * 0.14
	if _head:
		_head.rotation.y = -_steer_smooth * 0.30

	var wheel_angle := -_steer_smooth * 0.72
	var cs := cos(wheel_angle)
	var sn := sin(wheel_angle)
	_solve_arm_ik(_arm_l, Vector3(-_wheel_radius * cs, -_wheel_radius * sn, 0.0))
	_solve_arm_ik(_arm_r, Vector3(_wheel_radius * cs, _wheel_radius * sn, 0.0))
