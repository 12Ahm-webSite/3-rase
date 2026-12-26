class_name AirAIDriver
extends RefCounted

## Smooth 3D flight AI that flies through Sky Archipelago waypoints & Boost Rings!

var waypoints: Array[Vector3] = []
var current_index: int = 0
var altitude_offset: float = 0.0
var lateral_offset: float = 0.0
var skill_factor: float = 0.96


func setup(wp_list: Array[Vector3], lat: float = 0.0, alt: float = 0.0, skill: float = 0.96) -> void:
	waypoints = wp_list
	lateral_offset = lat
	altitude_offset = alt
	skill_factor = skill
	current_index = 0


func compute_input(plane: AirVehicle, _delta: float) -> RacerInput:
	var inp := RacerInput.new()
	if waypoints.is_empty() or not plane.can_drive:
		return inp

	var n := waypoints.size()
	var pos := plane.global_position
	var cur := waypoints[current_index]
	if pos.distance_to(cur) < 28.0:
		current_index = (current_index + 1) % n

	var aim_idx := (current_index + 1) % n
	var aim := waypoints[aim_idx] + Vector3(lateral_offset, altitude_offset, 0.0)
	var to_aim := (aim - pos).normalized()

	var fwd := plane.get_forward_dir()
	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z).normalized()
	var right := Vector3(-flat_fwd.z, 0.0, flat_fwd.x)
	var flat_aim := Vector3(to_aim.x, 0.0, to_aim.z).normalized()

	var yaw_err := atan2(right.dot(flat_aim), flat_fwd.dot(flat_aim))
	inp.steer = clampf(yaw_err * 2.2, -1.0, 1.0)
	inp.drift = absf(yaw_err) > 0.55

	var pitch_err := to_aim.y - fwd.y
	inp.throttle = clampf(pitch_err * 2.6, -1.0, 1.0)
	return inp
