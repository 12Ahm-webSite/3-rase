class_name AirVehicle
extends VehicleBase

## SkyDrift-inspired 3D arcade flight physics inheriting VehicleBase:
## - Auto-leveling pitch & responsive banked turning (A/D = yaw+roll, W/S = climb/dive)
## - Dive-to-Speed energy mechanic (diving gains airspeed, climbing slightly trades speed)
## - Knife-Edge Air Drift (Space/Shift) for razor-tight aerial corners + Boost on release!
## - Twin wingtip GPU particle trails

@export var cruise_speed: float = 48.0
@export var min_speed: float = 34.0
@export var boost_max_speed: float = 76.0
@export var yaw_rate: float = 1.95
@export var pitch_rate: float = 1.45
@export var model_path: String = "res://assets/vehicles/air/plane_01_void_striker.glb"

var yaw_angle: float = 0.0
var pitch_angle: float = 0.0
var roll_angle: float = 0.0
var boost_chain: int = 0
var drift_charge: float = 0.0
var barrel_roll_timer: float = 0.0
var barrel_roll_dir: float = 1.0
var _barrel_roll_angle: float = 0.0
var _shield_bubble: MeshInstance3D
var _prev_roll_btn: bool = false

var _visual_root: Node3D
var _trail_l: GPUParticles3D
var _trail_r: GPUParticles3D
var _flame_l: MeshInstance3D
var _flame_r: MeshInstance3D
var _last_steer: float = 0.0
var _was_drifting: bool = false


func _ready() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 2.0
	col.shape = sph
	add_child(col)

	var plane_res := load(model_path) as PackedScene
	if plane_res != null:
		var model := plane_res.instantiate()
		model.name = "PlaneModel"
		_visual_root.add_child(model)
		PBRMaterialLibrary.apply_to_node(model)

	_trail_l = _make_trail(Vector3(-3.35, -0.05, 1.1))
	_trail_r = _make_trail(Vector3(3.35, -0.05, 1.1))
	_visual_root.add_child(_trail_l)
	_visual_root.add_child(_trail_r)
	_build_afterburners()
	_shield_bubble = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 3.2
	sm.height = 4.2
	_shield_bubble.mesh = sm
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.55, 0.35, 1.0, 0.25)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.emission_enabled = true
	smat.emission = Color(0.32, 0.85, 1.0)
	smat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shield_bubble.material_override = smat
	_shield_bubble.visible = false
	add_child(_shield_bubble)


func set_shield_active(active: bool) -> void:
	if _shield_bubble:
		_shield_bubble.visible = active


func trigger_spinout(_duration: float = 0.9) -> void:
	trigger_barrel_roll(1.0)
	current_speed = maxf(min_speed, current_speed * 0.65)


func trigger_barrel_roll(dir: float = 1.0) -> void:
	if barrel_roll_timer > 0.0:
		return
	barrel_roll_timer = 0.55
	barrel_roll_dir = signf(dir) if absf(dir) > 0.05 else 1.0
	_barrel_roll_angle = 0.0
	apply_boost(1.28, 0.75)


func _build_afterburners() -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.03
	cone.bottom_radius = 0.34
	cone.height = 2.2
	cone.radial_segments = 12
	cone.rings = 6

	var fire_shader := load("res://assets/shaders/realistic_fire.gdshader") as Shader
	var mat: Material
	if fire_shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = fire_shader
		sm.set_shader_parameter("speed", 8.5)
		sm.set_shader_parameter("intensity", 3.0)
		sm.set_shader_parameter("blue_plasma", true)
		mat = sm
	for i in range(2):
		var sx := -3.35 if i == 0 else 3.35
		var fl := MeshInstance3D.new()
		fl.name = "Afterburner_%s" % ("L" if i == 0 else "R")
		fl.mesh = cone
		fl.material_override = mat
		fl.position = Vector3(sx, -0.05, 1.85)
		fl.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		_visual_root.add_child(fl)
		if i == 0:
			_flame_l = fl
		else:
			_flame_r = fl


func set_body_color(color: Color) -> void:
	var body := _visual_root.find_child("VoidStriker_Body", true, false) as MeshInstance3D
	if body == null or body.mesh == null:
		return
	for i in range(body.mesh.get_surface_count()):
		var mat := body.mesh.surface_get_material(i)
		if mat != null and mat.resource_name == "M_PlanePurple":
			var dup := mat.duplicate() as StandardMaterial3D
			if dup:
				dup.albedo_color = color
				body.set_surface_override_material(i, dup)
			break


func get_steer_amount() -> float:
	return _last_steer


func reset_to_pose(pos: Vector3, forward: Vector3) -> void:
	global_position = pos
	var flat := Vector3(forward.x, 0.0, forward.z)
	if flat.length_squared() < 0.001:
		flat = Vector3.FORWARD
	flat = flat.normalized()
	yaw_angle = atan2(-flat.x, -flat.z)
	pitch_angle = 0.0
	roll_angle = 0.0
	rotation = Vector3(0.0, yaw_angle, 0.0)
	current_speed = cruise_speed
	velocity = flat * cruise_speed
	boost_timer = 0.0
	boost_multiplier = 1.0
	boost_chain = 0
	drift_charge = 0.0
	barrel_roll_timer = 0.0
	_barrel_roll_angle = 0.0
	is_drifting = false
	_was_drifting = false
	set_shield_active(false)


func apply_boost(multiplier: float = 1.45, duration: float = 1.6, _launch_impulse: Vector3 = Vector3.ZERO, _forced_dir: Vector3 = Vector3.ZERO) -> void:
	boost_multiplier = maxf(boost_multiplier, multiplier)
	boost_timer = maxf(boost_timer, duration)
	current_speed = minf(maxf(current_speed, cruise_speed * multiplier), boost_max_speed)
	boost_started.emit(duration)


func apply_ring_boost() -> void:
	boost_chain += 1
	var mult := minf(1.32 + float(boost_chain) * 0.06, 1.58)
	apply_boost(mult, 1.85)


func apply_input(inp: RacerInput, delta: float) -> void:
	if not can_drive:
		velocity = Vector3.ZERO
		return

	if boost_timer > 0.0:
		boost_timer -= delta
		if boost_timer <= 0.0:
			boost_multiplier = 1.0
			boost_chain = 0

	var steer := inp.steer
	var pitch_in := inp.throttle  # W = climb/loop up, S = dive down
	_last_steer = steer

	# 360° Barrel Roll stunt (Q/Z/C on PC or 360° touch button on Mobile!)
	var want_roll := inp.barrel_roll
	if want_roll and not _prev_roll_btn:
		trigger_barrel_roll(steer if absf(steer) > 0.1 else 1.0)
	_prev_roll_btn = want_roll

	if barrel_roll_timer > 0.0:
		barrel_roll_timer = maxf(0.0, barrel_roll_timer - delta)
		_barrel_roll_angle += barrel_roll_dir * (TAU / 0.55) * delta
	else:
		_barrel_roll_angle = 0.0

	# Knife-Edge Air Drift (SkyDrift style)
	is_drifting = inp.drift and absf(steer) > 0.1
	if is_drifting:
		drift_charge = minf(drift_charge + delta * 0.85, 1.0)
	elif _was_drifting and drift_charge >= 0.45:
		apply_boost(1.32, 1.1)
		drift_charge = 0.0
	else:
		drift_charge = maxf(0.0, drift_charge - delta * 2.0)
	_was_drifting = is_drifting

	var drift_mult := 1.48 if is_drifting else 1.0
	yaw_angle -= steer * yaw_rate * drift_mult * delta
	# Aerobatic 360° vertical pitch loop enabled when holding W or S!
	pitch_angle = wrapf(pitch_angle + pitch_in * pitch_rate * 1.35 * delta, -PI, PI)
	if absf(pitch_in) < 0.08:
		pitch_angle = lerpf(pitch_angle, 0.0, clampf(2.4 * delta, 0.0, 1.0))

	var target_roll := -steer * deg_to_rad(68.0 if is_drifting else 46.0)
	roll_angle = lerpf(roll_angle, target_roll, clampf(7.5 * delta, 0.0, 1.0))

	rotation = Vector3(pitch_angle, yaw_angle, 0.0)
	_visual_root.rotation.z = roll_angle + _barrel_roll_angle

	# Dive-to-Speed energy mechanic!
	var dive_bonus := -sin(pitch_angle) * 18.0
	var target_spd := cruise_speed * boost_multiplier + dive_bonus
	target_spd = clampf(target_spd, min_speed, boost_max_speed)
	current_speed = lerpf(current_speed, target_spd, clampf(3.2 * delta, 0.0, 1.0))

	var fwd := -global_transform.basis.z
	velocity = fwd * current_speed
	# Solid physics move_and_slide() stops planes from clipping through islands, cave tunnel, and spire!
	move_and_slide()
	if is_on_wall():
		var wn := get_wall_normal()
		global_position += wn * 0.8
		var deflect := (fwd - wn * fwd.dot(wn))
		if deflect.length_squared() > 0.05:
			deflect = deflect.normalized()
			yaw_angle = lerpf(yaw_angle, atan2(-deflect.x, -deflect.z), 0.18)

	# Keep aircraft safely within vertical & generous 340m horizontal sky bounds
	global_position.y = clampf(global_position.y, 18.0, 130.0)
	var horiz := Vector2(global_position.x, global_position.z)
	if horiz.length() > 340.0:
		var clamped := horiz.normalized() * 340.0
		global_position.x = clamped.x
		global_position.z = clamped.y

	if _trail_l and _trail_r:
		_trail_l.emitting = true
		_trail_r.emitting = true

	var boosting := boost_timer > 0.0
	var jet_len := (1.85 if boosting else lerpf(0.85, 1.25, clampf(current_speed / 65.0, 0.0, 1.0))) * (0.9 + 0.2 * sin(Time.get_ticks_msec() * 0.055))
	for fl in [_flame_l, _flame_r]:
		if fl:
			fl.scale = Vector3(1.0, jet_len, 1.0)
			if fl.material_override is ShaderMaterial:
				(fl.material_override as ShaderMaterial).set_shader_parameter("blue_plasma", not boosting)


func _make_trail(pos: Vector3) -> GPUParticles3D:
	var gp := GPUParticles3D.new()
	gp.position = pos
	gp.amount = 36
	gp.lifetime = 0.45
	gp.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0, 1)
	pm.spread = 8.0
	pm.initial_velocity_min = 4.0
	pm.initial_velocity_max = 8.0
	pm.gravity = Vector3.ZERO
	gp.process_material = pm
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.28, 0.28, 0.42)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.28, 0.92, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.24, 0.88, 1.0)
	mat.emission_energy_multiplier = 2.8
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = mat
	gp.draw_pass_1 = mesh
	return gp
