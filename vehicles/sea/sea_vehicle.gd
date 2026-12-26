class_name SeaVehicle
extends VehicleBase

## Hydro-Arcade Boat Physics inheriting VehicleBase (ready for Phase 5 Mixed Race!):
## - Synced 4-point wave buoyancy matching ocean_waves.gdshader EXACTLY
## - High-speed Planing nose lift
## - Locked-direction Hydro-Drift (Space/Shift) with carving roll + Hydro-Turbo release
## - Ramp/Wave airborne launch with Wave-Jump landing boost!

@export var max_speed: float = 42.0
@export var boost_max_speed: float = 58.0
@export var launch_accel: float = 34.0
@export var top_accel: float = 15.0
@export var turn_speed: float = 2.15
@export var gravity_force: float = 28.0
@export var model_path: String = "res://assets/vehicles/sea/boat_01_void_wave.glb"

var drift_charge: float = 0.0
var drift_dir: float = 0.0
var _visual_root: Node3D
var _fx: BoatFX
var _shield_bubble: MeshInstance3D
var _last_steer: float = 0.0
var _on_water: bool = true
var _was_on_water: bool = true
var _air_launch_timer: float = 0.0
var _spinout_timer: float = 0.0
var _spinout_angle: float = 0.0
var wave_time: float = 0.0


static func get_wave_height(x: float, z: float, t: float) -> float:
	## EXACT match with calc_wave() in assets/shaders/ocean_waves.gdshader! (2 big + 2 small waves)
	var big1 := sin(x * 0.048 + t * 1.25) * 0.92
	var big2 := cos(z * 0.042 - t * 1.08) * 0.68
	var sm1 := sin((x + z) * 0.135 + t * 2.55) * 0.24
	var sm2 := cos((x * 0.18 - z * 0.15) - t * 2.90) * 0.14
	return big1 + big2 + sm1 + sm2


func _ready() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 1.15
	cap.height = 4.2
	col.shape = cap
	col.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	col.position = Vector3(0.0, 0.65, 0.0)
	add_child(col)
	wall_min_slide_angle = deg_to_rad(10.0)
	safe_margin = 0.08

	var boat_res := load(model_path) as PackedScene
	if boat_res != null:
		var model := boat_res.instantiate()
		model.name = "BoatModel"
		_visual_root.add_child(model)
		PBRMaterialLibrary.apply_to_node(model)

	_fx = BoatFX.new()
	_fx.name = "BoatFX"
	_visual_root.add_child(_fx)

	_shield_bubble = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 2.6
	sm.height = 3.2
	_shield_bubble.mesh = sm
	_shield_bubble.position = Vector3(0.0, 1.0, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.35, 1.0, 0.28)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.28, 0.88, 1.0)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shield_bubble.material_override = mat
	_shield_bubble.visible = false
	add_child(_shield_bubble)


func set_body_color(color: Color) -> void:
	var body := _visual_root.find_child("VoidWave_Body", true, false) as MeshInstance3D
	if body == null or body.mesh == null:
		return
	for i in range(body.mesh.get_surface_count()):
		var mat := body.get_active_material(i)
		if mat != null and mat.resource_name == "M_BoatPurple":
			var dup := mat.duplicate() as StandardMaterial3D
			if dup:
				dup.albedo_color = color
				body.set_surface_override_material(i, dup)
			break


func get_steer_amount() -> float:
	return _last_steer


func set_shield_active(active: bool) -> void:
	if _shield_bubble:
		_shield_bubble.visible = active


func trigger_spinout(duration: float = 1.0) -> void:
	_spinout_timer = maxf(_spinout_timer, duration)
	drift_dir = 0.0
	drift_charge = 0.0
	velocity.x *= 0.4
	velocity.z *= 0.4


func apply_boost(multiplier: float = 1.38, duration: float = 1.4, launch_impulse: Vector3 = Vector3.ZERO, forced_dir: Vector3 = Vector3.ZERO) -> void:
	boost_multiplier = maxf(boost_multiplier, clampf(multiplier, 1.2, 1.5))
	boost_timer = maxf(boost_timer, duration)
	var bdir := forced_dir if forced_dir.length_squared() > 0.01 else get_forward_dir()
	var flat := Vector3(bdir.x, 0.0, bdir.z).normalized()
	var target_burst := minf(max_speed * boost_multiplier, boost_max_speed)
	velocity.x = flat.x * target_burst
	velocity.z = flat.z * target_burst
	if launch_impulse.length_squared() > 0.01:
		velocity.y = maxf(velocity.y, launch_impulse.y)
		_air_launch_timer = 0.72
	boost_started.emit(duration)


func reset_to_pose(pos: Vector3, forward: Vector3) -> void:
	super.reset_to_pose(pos, forward)
	drift_charge = 0.0
	drift_dir = 0.0
	_air_launch_timer = 0.0
	_spinout_timer = 0.0
	_spinout_angle = 0.0
	set_shield_active(false)


func apply_input(inp: RacerInput, delta: float) -> void:
	wave_time += delta
	if boost_timer > 0.0:
		boost_timer -= delta
		if boost_timer <= 0.0:
			boost_multiplier = 1.0
	if _air_launch_timer > 0.0:
		_air_launch_timer -= delta
	if _spinout_timer > 0.0:
		_spinout_timer = maxf(0.0, _spinout_timer - delta)
		_spinout_angle += delta * 12.0
	else:
		_spinout_angle = lerpf(_spinout_angle, 0.0, clampf(10.0 * delta, 0.0, 1.0))

	var throttle := inp.throttle if (can_drive and _spinout_timer <= 0.0) else 0.0
	var steer := inp.steer if (can_drive and _spinout_timer <= 0.0) else 0.0
	var want_drift := inp.drift if (can_drive and _spinout_timer <= 0.0) else false
	_last_steer = steer

	var fwd := get_forward_dir()
	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z).normalized()
	var right := Vector3(-flat_fwd.z, 0.0, flat_fwd.x)
	var horiz_vel := Vector3(velocity.x, 0.0, velocity.z)
	var fwd_spd := horiz_vel.dot(flat_fwd)

	# Tighter, grippier Hydro-Drift carving (no excessive sideways sliding!)
	if want_drift and _on_water and fwd_spd > 12.0:
		if drift_dir == 0.0 and absf(steer) > 0.16:
			drift_dir = signf(steer)
	else:
		if drift_dir != 0.0 and drift_charge >= 0.45:
			apply_boost(1.34, 1.2)
		drift_dir = 0.0
		drift_charge = maxf(0.0, drift_charge - delta * 3.5)
	is_drifting = drift_dir != 0.0
	if is_drifting:
		drift_charge = minf(drift_charge + delta * 0.72, 1.0)

	# Crisp predictable boat carving yaw (reduced over-rotation during drift!)
	var turn_factor := clampf(absf(fwd_spd) / 6.0, 0.35, 1.0)
	var yaw_rate := (-(drift_dir * 0.44 + steer * 0.56) * turn_speed * 1.12) if is_drifting else (-steer * turn_speed)
	rotate_y(yaw_rate * turn_factor * delta)

	fwd = get_forward_dir()
	flat_fwd = Vector3(fwd.x, 0.0, fwd.z).normalized()
	right = Vector3(-flat_fwd.z, 0.0, flat_fwd.x)

	# Hydro planing thrust + water drag
	var eff_max := minf(max_speed * boost_multiplier, boost_max_speed)
	var spd_norm := clampf(absf(fwd_spd) / max_speed, 0.0, 1.0)
	var accel := lerpf(launch_accel, top_accel, spd_norm * spd_norm)
	if boost_timer > 0.0:
		fwd_spd = move_toward(fwd_spd, eff_max, launch_accel * 1.5 * delta)
	elif throttle > 0.05:
		fwd_spd = move_toward(fwd_spd, eff_max * throttle, accel * delta)
	elif throttle < -0.05:
		fwd_spd = move_toward(fwd_spd, -12.0, 28.0 * delta)
	else:
		fwd_spd = move_toward(fwd_spd, 0.0, 10.5 * delta)

	var lat_spd := horiz_vel.dot(right)
	if is_drifting:
		lat_spd = lerpf(lat_spd, -drift_dir * clampf(fwd_spd * 0.14, 1.8, 4.8), clampf(6.5 * delta, 0.0, 1.0))
	else:
		lat_spd = move_toward(lat_spd, 0.0, 34.0 * delta)

	velocity.x = flat_fwd.x * fwd_spd + right.x * lat_spd
	velocity.z = flat_fwd.z * fwd_spd + right.z * lat_spd

	# === SYNCED 4-POINT WAVE BUOYANCY ===
	var p := global_position
	var h_center := get_wave_height(p.x, p.z, wave_time)
	var h_bow := get_wave_height(p.x + flat_fwd.x * 2.0, p.z + flat_fwd.z * 2.0, wave_time)
	var h_stern := get_wave_height(p.x - flat_fwd.x * 2.0, p.z - flat_fwd.z * 2.0, wave_time)
	var h_port := get_wave_height(p.x - right.x * 1.3, p.z - right.z * 1.3, wave_time)
	var h_stbd := get_wave_height(p.x + right.x * 1.3, p.z + right.z * 1.3, wave_time)

	_was_on_water = _on_water
	if p.y <= h_center + 0.65 and _air_launch_timer <= 0.0:
		_on_water = true
		var target_y := h_center + 0.15
		velocity.y = (target_y - p.y) * 14.0
		# Wave-Jump landing boost + dual side splash burst!
		if not _was_on_water:
			if _fx:
				_fx.trigger_landing_splash()
			if velocity.y < -3.0:
				apply_boost(1.26, 0.85)
	else:
		_on_water = false
		velocity.y -= gravity_force * delta

	# Solid physics move_and_slide() prevents clipping through islands, piers, lighthouse, and shipwreck!
	move_and_slide()
	if is_on_wall() and current_speed > 4.0:
		var wn := get_wall_normal()
		wn.y = 0.0
		if wn.length_squared() > 0.01:
			wn = wn.normalized()
			var slide_dir := flat_fwd - wn * flat_fwd.dot(wn)
			if slide_dir.length_squared() > 0.05:
				slide_dir = slide_dir.normalized()
				rotate_y(clampf(flat_fwd.cross(slide_dir).y * 3.5 * delta, -0.09, 0.09))

	# Outer ocean arena soft clamp (generous 320m radius for 2.2x bigger Triple Horizon!)
	var dist_from_center := Vector2(global_position.x, global_position.z).length()
	if dist_from_center > 320.0:
		var inward := Vector2(global_position.x, global_position.z).normalized() * 320.0
		global_position.x = inward.x
		global_position.z = inward.y

	current_speed = Vector3(velocity.x, 0.0, velocity.z).length()

	# Wave pitch/roll + Planing nose lift + Hydro-Drift inward bank!
	var wave_pitch := atan2(h_bow - h_stern, 4.0)
	var plane_lift := clampf(fwd_spd / max_speed, 0.0, 1.0) * 0.10
	var wave_roll := atan2(h_port - h_stbd, 2.6)
	var carve_roll := (drift_dir * 0.34 if is_drifting else steer * 0.18) * clampf(absf(fwd_spd) / 22.0, 0.0, 1.0)
	var yaw_kick := -drift_dir * 0.28 if is_drifting else 0.0

	_visual_root.rotation = Vector3(
		lerpf(_visual_root.rotation.x, wave_pitch + plane_lift, clampf(8.0 * delta, 0.0, 1.0)),
		lerpf(_visual_root.rotation.y, yaw_kick, clampf(8.0 * delta, 0.0, 1.0)) + _spinout_angle,
		lerpf(_visual_root.rotation.z, wave_roll - carve_roll, clampf(8.0 * delta, 0.0, 1.0))
	)
	if _fx:
		_fx.update_fx(current_speed, _on_water, is_drifting, boost_timer > 0.0)
