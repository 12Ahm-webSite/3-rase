class_name LandVehicle
extends VehicleBase

## Juicy Mario-Kart / Beach-Buggy arcade physics:
## - Progressive torque curve (punchy launch -> smooth pull -> fast top end)
## - True locked-direction Hop + Drift with visual tail-kick, counter-steering,
##   and 2-tier Mini-Turbo (Cyan spark -> Gold Super-Turbo) on release!
## - Smooth guardrail sliding with zero corner snagging

@export var max_speed: float = 38.0
@export var boost_max_speed: float = 54.0
@export var reverse_speed: float = 14.0
@export var launch_accel: float = 48.0
@export var top_accel: float = 18.0
@export var braking: float = 58.0
@export var coast_drag: float = 13.0
@export var turn_speed: float = 2.45
@export var grip_normal: float = 16.0
@export var gravity_force: float = 34.0
@export var model_path: String = "res://assets/vehicles/land/buggy_01/buggy_01.glb"

var drift_charge: float = 0.0   # 0.0 .. 1.0 (0.45 = Mini-Turbo, 0.85 = Super-Turbo)
var drift_tier: int = 0         # 0 = none, 1 = cyan mini, 2 = gold super
var drift_dir: float = 0.0      # -1.0 (left), +1.0 (right), 0.0 (not drifting)

var _visual_root: Node3D
var _fx: BuggyFX
var _wheel_fl: Node3D
var _wheel_fr: Node3D
var _wheel_rl: Node3D
var _wheel_rr: Node3D
var _flame_l: MeshInstance3D
var _flame_r: MeshInstance3D
var _ground_ray: RayCast3D
var _ground_normal: Vector3 = Vector3.UP
var _steer_visual: float = 0.0
var _drift_yaw_visual: float = 0.0
var _wheel_spin: float = 0.0
var _last_steer_input: float = 0.0
var _hop_visual_y: float = 0.0
var _hop_vel_y: float = 0.0
var _air_launch_timer: float = 0.0
var _grounded_coyote: float = 0.0
var _prev_drift_btn: bool = false
var _was_grounded: bool = true
var landing_impact: float = 0.0  # Read by ChaseCamera for subtle landing thump
var _shield_bubble: MeshInstance3D
var _spinout_timer: float = 0.0
var _spinout_angle: float = 0.0


func _ready() -> void:
	floor_max_angle = deg_to_rad(55.0)
	floor_snap_length = 0.65
	safe_margin = 0.08
	max_slides = 6
	wall_min_slide_angle = deg_to_rad(10.0)
	_ensure_collision_and_visuals()


func _ensure_collision_and_visuals() -> void:
	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var cap := CapsuleShape3D.new()
		cap.radius = 0.72
		cap.height = 2.95
		col.shape = cap
		col.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		col.position = Vector3(0.0, 0.72, 0.0)
		add_child(col)

	_ground_ray = get_node_or_null("GroundRay") as RayCast3D
	if _ground_ray == null:
		_ground_ray = RayCast3D.new()
		_ground_ray.name = "GroundRay"
		_ground_ray.position = Vector3(0.0, 0.75, 0.0)
		_ground_ray.target_position = Vector3(0.0, -2.1, 0.0)
		_ground_ray.enabled = true
		add_child(_ground_ray)

	_visual_root = get_node_or_null("VisualRoot") as Node3D
	if _visual_root == null:
		_visual_root = Node3D.new()
		_visual_root.name = "VisualRoot"
		add_child(_visual_root)
		var buggy_res := load(model_path) as PackedScene
		if buggy_res != null:
			var model := buggy_res.instantiate()
			model.name = "BuggyModel"
			_visual_root.add_child(model)
			PBRMaterialLibrary.apply_to_node(model)
		_build_exhaust_flames()
		_fx = BuggyFX.new()
		_fx.name = "BuggyFX"
		add_child(_fx)
		_build_shield_bubble()

	_wheel_fl = _visual_root.find_child("Wheel_FL", true, false) as Node3D
	_wheel_fr = _visual_root.find_child("Wheel_FR", true, false) as Node3D
	_wheel_rl = _visual_root.find_child("Wheel_RL", true, false) as Node3D
	_wheel_rr = _visual_root.find_child("Wheel_RR", true, false) as Node3D


func _build_exhaust_flames() -> void:
	var flame_mesh := CylinderMesh.new()
	flame_mesh.top_radius = 0.02
	flame_mesh.bottom_radius = 0.22
	flame_mesh.height = 1.45
	flame_mesh.radial_segments = 12
	flame_mesh.rings = 6

	var fire_shader := load("res://assets/shaders/realistic_fire.gdshader") as Shader
	var mat: Material
	if fire_shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = fire_shader
		sm.set_shader_parameter("speed", 7.2)
		sm.set_shader_parameter("intensity", 2.8)
		mat = sm
	else:
		var std := StandardMaterial3D.new()
		std.albedo_color = Color(1.0, 0.52, 0.12)
		std.emission_enabled = true
		std.emission = Color(1.0, 0.52, 0.12)
		std.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat = std

	for i in range(2):
		var sx := -0.34 if i == 0 else 0.34
		var fl := MeshInstance3D.new()
		fl.name = "Flame_%s" % ("L" if i == 0 else "R")
		fl.mesh = flame_mesh
		fl.material_override = mat
		fl.position = Vector3(sx, 0.68, 2.38)
		fl.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		fl.visible = false
		_visual_root.add_child(fl)
		if i == 0:
			_flame_l = fl
		else:
			_flame_r = fl


func _build_shield_bubble() -> void:
	_shield_bubble = MeshInstance3D.new()
	_shield_bubble.name = "VoidShieldBubble"
	var sm := SphereMesh.new()
	sm.radius = 2.05
	sm.height = 3.2
	sm.radial_segments = 16
	sm.rings = 10
	_shield_bubble.mesh = sm
	_shield_bubble.position = Vector3(0.0, 0.95, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.35, 1.0, 0.28)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.32, 0.85, 1.0)
	mat.emission_energy_multiplier = 1.6
	mat.rim_enabled = true
	mat.rim = 0.9
	mat.roughness = 0.1
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shield_bubble.material_override = mat
	_shield_bubble.visible = false
	add_child(_shield_bubble)


func set_shield_active(active: bool) -> void:
	if _shield_bubble:
		_shield_bubble.visible = active


func trigger_spinout(duration: float = 1.1) -> void:
	_spinout_timer = maxf(_spinout_timer, duration)
	drift_dir = 0.0
	drift_charge = 0.0
	drift_tier = 0
	boost_timer = 0.0
	boost_multiplier = 1.0
	velocity.x *= 0.35
	velocity.z *= 0.35


func set_body_color(color: Color) -> void:
	_ensure_collision_and_visuals()
	var body_mesh := _visual_root.find_child("Buggy_Body", true, false) as MeshInstance3D
	if body_mesh == null or body_mesh.mesh == null:
		return
	for surf_idx in range(body_mesh.mesh.get_surface_count()):
		var mat := body_mesh.get_active_material(surf_idx)
		if mat != null and mat.resource_name == "M_BuggyBody":
			var copy_mat := mat.duplicate() as StandardMaterial3D
			if copy_mat != null:
				copy_mat.albedo_color = color
				body_mesh.set_surface_override_material(surf_idx, copy_mat)
			break


func get_steer_amount() -> float:
	return _last_steer_input


func get_speed_ratio() -> float:
	return clampf(current_speed / max_speed, 0.0, 1.45)


func apply_boost(multiplier: float = 1.40, duration: float = 1.4, launch_impulse: Vector3 = Vector3.ZERO, forced_dir: Vector3 = Vector3.ZERO) -> void:
	var capped_mult := clampf(multiplier, 1.2, 1.45)
	boost_multiplier = maxf(boost_multiplier, capped_mult)
	boost_timer = maxf(boost_timer, duration)

	# Use track pad direction when forced (prevents backwards boost pads from blasting wrong way!)
	var boost_dir := forced_dir if forced_dir.length_squared() > 0.01 else get_forward_dir()
	var flat_dir := Vector3(boost_dir.x, 0.0, boost_dir.z)
	if flat_dir.length_squared() > 0.001:
		flat_dir = flat_dir.normalized()
		# Gently snap vehicle yaw forward if driving backwards onto a track boost pad!
		var cur_fwd_dir := Vector3(get_forward_dir().x, 0.0, get_forward_dir().z).normalized()
		if forced_dir.length_squared() > 0.01 and cur_fwd_dir.dot(flat_dir) < -0.15:
			look_at(global_position + flat_dir, Vector3.UP)
		var target_burst := minf(max_speed * capped_mult, boost_max_speed)
		velocity.x = flat_dir.x * target_burst
		velocity.z = flat_dir.z * target_burst

	if launch_impulse.length_squared() > 0.01:
		velocity.x = launch_impulse.x
		velocity.z = launch_impulse.z
		velocity.y = maxf(velocity.y, launch_impulse.y)
		_air_launch_timer = 0.85

	boost_started.emit(duration)


func reset_to_pose(pos: Vector3, forward: Vector3) -> void:
	super.reset_to_pose(pos, forward)
	drift_charge = 0.0
	drift_tier = 0
	drift_dir = 0.0
	_prev_drift_btn = false
	_drift_yaw_visual = 0.0
	_air_launch_timer = 0.0
	_hop_visual_y = 0.0
	_hop_vel_y = 0.0
	landing_impact = 0.0
	_spinout_timer = 0.0
	_spinout_angle = 0.0
	set_shield_active(false)
	_ground_normal = Vector3.UP


func apply_input(inp: RacerInput, delta: float) -> void:
	landing_impact = maxf(0.0, landing_impact - delta * 4.5)
	if boost_timer > 0.0:
		boost_timer -= delta
		if boost_timer <= 0.0:
			boost_multiplier = 1.0
	if _air_launch_timer > 0.0:
		_air_launch_timer -= delta
	if _spinout_timer > 0.0:
		_spinout_timer = maxf(0.0, _spinout_timer - delta)
		_spinout_angle += delta * 12.5
	else:
		_spinout_angle = lerpf(_spinout_angle, 0.0, clampf(12.0 * delta, 0.0, 1.0))

	var throttle := inp.throttle if (can_drive and _spinout_timer <= 0.0) else 0.0
	var steer := inp.steer if (can_drive and _spinout_timer <= 0.0) else 0.0
	var want_drift := inp.drift if (can_drive and _spinout_timer <= 0.0) else false
	_last_steer_input = steer

	var ray_hit := _ground_ray != null and _ground_ray.is_colliding()
	if is_on_floor() or ray_hit:
		_grounded_coyote = 0.14
	else:
		_grounded_coyote = maxf(0.0, _grounded_coyote - delta)
	var grounded := _grounded_coyote > 0.0 and _air_launch_timer <= 0.0

	if grounded and not _was_grounded and velocity.y < -7.5:
		landing_impact = clampf(-velocity.y / 22.0, 0.2, 1.0)
	_was_grounded = grounded

	if ray_hit:
		_ground_normal = _ground_normal.lerp(_ground_ray.get_collision_normal(), clampf(12.0 * delta, 0.0, 1.0)).normalized()
	else:
		_ground_normal = _ground_normal.lerp(Vector3.UP, clampf(3.0 * delta, 0.0, 1.0)).normalized()

	var fwd := -global_transform.basis.z
	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z)
	flat_fwd = flat_fwd.normalized() if flat_fwd.length_squared() > 0.001 else Vector3.FORWARD

	var horiz_vel := Vector3(velocity.x, 0.0, velocity.z)
	var forward_speed := horiz_vel.dot(flat_fwd)

	# === TRUE LOCKED-DIRECTION ARCADE DRIFT (Mario Kart / Beach Buggy style) ===
	var just_pressed_drift := want_drift and not _prev_drift_btn
	_prev_drift_btn = want_drift

	if just_pressed_drift and grounded and forward_speed > 8.0:
		_hop_vel_y = 3.6  # Snappy hop cue even before steering locks!

	if want_drift and grounded and forward_speed > 10.5:
		if drift_dir == 0.0 and absf(steer) > 0.12:
			drift_dir = signf(steer)
			_hop_vel_y = maxf(_hop_vel_y, 3.6)
	else:
		# Release drift -> award Mini-Turbo or Super-Turbo!
		if drift_dir != 0.0:
			if drift_tier == 2:
				apply_boost(1.42, 1.55)
			elif drift_tier == 1:
				apply_boost(1.28, 0.95)
		drift_dir = 0.0
		drift_charge = maxf(0.0, drift_charge - delta * 3.0)
		drift_tier = 0

	is_drifting = drift_dir != 0.0

	# Charge faster when leaning INTO the drift, hold steady when counter-steering!
	if is_drifting:
		var same_side := clampf(steer * drift_dir, -0.5, 1.0)
		var charge_rate := lerpf(0.28, 0.72, (same_side + 0.5) / 1.5)
		drift_charge = minf(drift_charge + delta * charge_rate, 1.0)
		drift_tier = 2 if drift_charge >= 0.85 else (1 if drift_charge >= 0.42 else 0)

	# Steering math:
	# - Normal: crisp speed-sensitive turn
	# - Drifting: committed arc biased in drift_dir; steer into = tight apex, steer opposite = wide sweep!
	var speed_factor := clampf(absf(forward_speed) / 4.0, 0.0, 1.0)
	var rev_sign := -1.0 if forward_speed < -0.5 else 1.0
	var yaw_rate := 0.0
	if is_drifting:
		var drift_steer := drift_dir * 0.72 + steer * 0.65  # range ~0.07 .. 1.37 along drift_dir
		yaw_rate = -drift_steer * turn_speed * 1.15
	else:
		var high_speed_damp := lerpf(1.0, 0.74, clampf((absf(forward_speed) - 18.0) / 30.0, 0.0, 1.0))
		yaw_rate = -steer * turn_speed * high_speed_damp * rev_sign
	if not grounded:
		yaw_rate *= 0.28
	rotate_y(yaw_rate * speed_factor * delta)

	# Recompute basis after yaw
	fwd = -global_transform.basis.z
	flat_fwd = Vector3(fwd.x, 0.0, fwd.z).normalized()
	var right := Vector3(-flat_fwd.z, 0.0, flat_fwd.x)

	if _air_launch_timer <= 0.0:
		var eff_max := minf(max_speed * boost_multiplier, boost_max_speed)
		# Progressive torque curve: explosive off the line, smooth realistic top-end pull!
		var spd_norm := clampf(absf(forward_speed) / max_speed, 0.0, 1.0)
		var curve_accel := lerpf(launch_accel, top_accel, spd_norm * spd_norm)

		if boost_timer > 0.0:
			forward_speed = move_toward(forward_speed, eff_max, launch_accel * 1.65 * delta)
		elif throttle > 0.05:
			var accel_rate := curve_accel * (0.90 if is_drifting else 1.0)
			forward_speed = move_toward(forward_speed, eff_max * throttle, accel_rate * delta)
		elif throttle < -0.05:
			if forward_speed > 1.2:
				forward_speed = move_toward(forward_speed, 0.0, braking * delta)
			else:
				forward_speed = move_toward(forward_speed, -reverse_speed * absf(throttle), launch_accel * 0.65 * delta)
		else:
			forward_speed = move_toward(forward_speed, 0.0, coast_drag * delta)

		# True lateral slide while drifting (smooth outward tail push!)
		var lateral_speed := horiz_vel.dot(right)
		if not grounded:
			lateral_speed = move_toward(lateral_speed, 0.0, 10.0 * delta)
		elif is_drifting:
			var target_slide := -drift_dir * clampf(forward_speed * 0.34, 4.5, 11.5)
			lateral_speed = lerpf(lateral_speed, target_slide, clampf(5.5 * delta, 0.0, 1.0))
		else:
			lateral_speed = move_toward(lateral_speed, 0.0, grip_normal * 9.5 * delta)

		var new_horiz := flat_fwd * forward_speed + right * lateral_speed
		velocity.x = new_horiz.x
		velocity.z = new_horiz.z

	if is_on_floor() and _air_launch_timer <= 0.0:
		if velocity.y < 0.0:
			velocity.y = -1.5
	else:
		velocity.y -= gravity_force * delta

	move_and_slide()

	if is_on_wall() and current_speed > 6.0:
		var wn := get_wall_normal()
		wn.y = 0.0
		if wn.length_squared() > 0.01:
			wn = wn.normalized()
			var slide_dir := flat_fwd - wn * flat_fwd.dot(wn)
			if slide_dir.length_squared() > 0.05:
				slide_dir = slide_dir.normalized()
				var cross_y := flat_fwd.cross(slide_dir).y
				rotate_y(clampf(cross_y * 3.5 * delta, -0.08, 0.08))

	current_speed = Vector3(velocity.x, 0.0, velocity.z).length()
	_update_visuals(steer, forward_speed, delta)
	if _fx:
		_fx.update_fx(current_speed, grounded, is_drifting, drift_tier, boost_timer > 0.0)


func _update_visuals(steer: float, forward_speed: float, delta: float) -> void:
	if _visual_root == null:
		return

	# Crisp hop visual bounce
	if _hop_visual_y > 0.0 or _hop_vel_y > 0.0:
		_hop_visual_y += _hop_vel_y * delta
		_hop_vel_y -= 24.0 * delta
		if _hop_visual_y <= 0.0:
			_hop_visual_y = 0.0
			_hop_vel_y = 0.0
	_visual_root.position.y = _hop_visual_y

	# Visual tail kick-out during drift (unmistakable power-slide angle!)
	var target_yaw := -drift_dir * 0.34 if is_drifting else 0.0
	_drift_yaw_visual = lerpf(_drift_yaw_visual, target_yaw, clampf(9.0 * delta, 0.0, 1.0))

	var local_up := global_transform.basis.inverse() * _ground_normal
	var target_pitch := clampf(-atan2(local_up.z, local_up.y), -0.42, 0.42)
	# Subtle squat back on hard boost/launch
	if boost_timer > 0.0:
		target_pitch -= 0.05
	var target_roll := clampf(atan2(local_up.x, local_up.y), -0.32, 0.32)
	var lean_dir := drift_dir if is_drifting else steer
	target_roll += lean_dir * (0.20 if is_drifting else 0.08) * clampf(absf(forward_speed) / 22.0, 0.0, 1.0)

	_visual_root.rotation = Vector3(
		lerpf(_visual_root.rotation.x, target_pitch, clampf(12.0 * delta, 0.0, 1.0)),
		_drift_yaw_visual + _spinout_angle,
		lerpf(_visual_root.rotation.z, target_roll, clampf(12.0 * delta, 0.0, 1.0))
	)
	if _shield_bubble and _shield_bubble.visible:
		_shield_bubble.rotation.y += delta * 2.2

	# Front wheel counter-steer visually during drift!
	var visual_steer := (steer * 0.6 - drift_dir * 0.35) if is_drifting else steer
	_steer_visual = lerpf(_steer_visual, -visual_steer * 0.52, clampf(16.0 * delta, 0.0, 1.0))
	_wheel_spin -= (forward_speed / 0.46) * delta
	if _wheel_fl:
		_wheel_fl.rotation = Vector3(_wheel_spin, _steer_visual, 0.0)
	if _wheel_fr:
		_wheel_fr.rotation = Vector3(_wheel_spin, _steer_visual, 0.0)
	if _wheel_rl:
		_wheel_rl.rotation.x = _wheel_spin
	if _wheel_rr:
		_wheel_rr.rotation.x = _wheel_spin

	# Realistic shader exhaust flames (orange roaring fire on drift, blue plasma on nitro!)
	var show_flames := boost_timer > 0.0 or drift_tier >= 1
	var pulse := 0.88 + 0.24 * sin(Time.get_ticks_msec() * 0.05)
	var scale_len := (1.55 if boost_timer > 0.0 else (1.05 if drift_tier == 2 else 0.78)) * pulse
	var use_blue := boost_timer > 0.0 or drift_tier == 1
	for fl in [_flame_l, _flame_r]:
		if fl:
			fl.visible = show_flames
			if show_flames:
				fl.scale = Vector3(1.0, scale_len, 1.0)
				if fl.material_override is ShaderMaterial:
					(fl.material_override as ShaderMaterial).set_shader_parameter("blue_plasma", use_blue)
