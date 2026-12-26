class_name VehicleBase
extends CharacterBody3D

## Base contract shared by Land, Air, and Sea vehicles so RaceManager and
## future Mixed-Race vehicle transitions never depend on one physics type.

signal boost_started(duration: float)

var can_drive: bool = false
var current_speed: float = 0.0
var is_drifting: bool = false
var boost_timer: float = 0.0
var boost_multiplier: float = 1.0


func apply_input(_inp: RacerInput, _delta: float) -> void:
	pass


func apply_boost(_multiplier: float = 1.5, _duration: float = 1.6, _launch_impulse: Vector3 = Vector3.ZERO, _forced_dir: Vector3 = Vector3.ZERO) -> void:
	boost_multiplier = maxf(boost_multiplier, _multiplier)
	boost_timer = maxf(boost_timer, _duration)
	if _launch_impulse.length_squared() > 0.01:
		velocity += _launch_impulse
	boost_started.emit(_duration)


func get_speed() -> float:
	return current_speed


func get_forward_dir() -> Vector3:
	return -global_transform.basis.z


func get_driver_seat() -> Node3D:
	return find_child("DriverSeat", true, false) as Node3D


func reset_to_pose(pos: Vector3, forward: Vector3) -> void:
	global_position = pos
	var flat_fwd := Vector3(forward.x, 0.0, forward.z)
	if flat_fwd.length_squared() < 0.001:
		flat_fwd = Vector3.FORWARD
	look_at(pos + flat_fwd.normalized(), Vector3.UP)
	velocity = Vector3.ZERO
	current_speed = 0.0
	is_drifting = false
	boost_timer = 0.0
	boost_multiplier = 1.0
