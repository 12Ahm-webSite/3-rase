class_name ChaseCamera
extends Camera3D

## Low, dynamic arcade chase camera tuned for strong speed sensation:
## - Lower behind-bumper framing makes 130+ KM/H feel legitimately fast
## - Responsive FOV kick (68 -> 90 on boost)
## - Subtle high-speed rumble + landing impact bump (never nauseating!)

@export var target: VehicleBase
@export var follow_distance: float = 6.5
@export var follow_height: float = 2.85
@export var look_ahead_height: float = 1.35
@export var position_smooth: float = 10.5
@export var base_fov: float = 68.0
@export var fast_fov: float = 80.0
@export var boost_fov: float = 91.0

var _smoothed_forward: Vector3 = Vector3.FORWARD
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


func snap_to_target() -> void:
	if target == null:
		return
	var fwd := target.get_forward_dir()
	fwd.y = 0.0
	_smoothed_forward = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
	global_position = target.global_position - _smoothed_forward * follow_distance + Vector3(0.0, follow_height, 0.0)
	look_at(target.global_position + Vector3(0.0, look_ahead_height, 0.0), Vector3.UP)


func _physics_process(delta: float) -> void:
	if target == null:
		return

	var raw_fwd := target.get_forward_dir()
	var flat_fwd := Vector3(raw_fwd.x, 0.0, raw_fwd.z)
	if flat_fwd.length_squared() > 0.001:
		flat_fwd = flat_fwd.normalized()
		# Slightly looser yaw follow during drift so you see the buggy's tail kick out dramatically!
		var yaw_follow := 4.4 if target.is_drifting else 7.2
		_smoothed_forward = _smoothed_forward.slerp(flat_fwd, clampf(yaw_follow * delta, 0.0, 1.0)).normalized()

	var spd_ratio := clampf(target.get_speed() / 38.0, 0.0, 1.4)
	var boosting := target.boost_timer > 0.0
	var dyn_dist := follow_distance + spd_ratio * 0.85 + (0.6 if boosting else 0.0)
	var dyn_height := follow_height - clampf(spd_ratio * 0.25, 0.0, 0.32)
	var desired_pos := target.global_position - _smoothed_forward * dyn_dist + Vector3(0.0, dyn_height, 0.0)

	# Subtle tactile rumble during boost or hard jump landing
	var shake_amt := 0.0
	if boosting:
		shake_amt += 0.055
	if target is LandVehicle:
		shake_amt += (target as LandVehicle).landing_impact * 0.16
	if shake_amt > 0.001:
		desired_pos += Vector3(
			_rng.randf_range(-shake_amt, shake_amt),
			_rng.randf_range(-shake_amt, shake_amt),
			0.0
		)

	global_position = global_position.lerp(desired_pos, clampf(position_smooth * delta, 0.0, 1.0))

	var look_target := target.global_position + _smoothed_forward * 4.5 + Vector3(0.0, look_ahead_height, 0.0)
	if global_position.distance_squared_to(look_target) > 0.05:
		look_at(look_target, Vector3.UP)

	var target_fov := lerpf(base_fov, fast_fov, clampf(spd_ratio, 0.0, 1.0))
	if boosting:
		target_fov = boost_fov
	fov = lerpf(fov, target_fov, clampf(7.5 * delta, 0.0, 1.0))
