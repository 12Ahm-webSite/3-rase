class_name SeaAIDriver
extends RefCounted

## Smooth wave-carving boat AI steering through buoys, Boost Gates, and the Glowing Sea Cave!

var waypoints: Array[Vector3] = []
var forwards: Array[Vector3] = []
var current_index: int = 0
var base_lane: float = 0.0
var skill_factor: float = 0.94


func setup(track: SeaTrack, lane: float = 0.0, skill: float = 0.94) -> void:
	waypoints = track.waypoints
	forwards = track.waypoint_forwards
	base_lane = clampf(lane, -5.0, 5.0)
	skill_factor = clampf(skill, 0.84, 1.0)
	current_index = 0


func sync_to_position(pos: Vector3) -> void:
	if waypoints.is_empty():
		return
	var best_i := 0
	var best_d := INF
	for i in range(waypoints.size()):
		var d := pos.distance_squared_to(waypoints[i])
		if d < best_d:
			best_d = d
			best_i = i
	current_index = best_i


func compute_input(boat: SeaVehicle, _delta: float) -> RacerInput:
	var inp := RacerInput.new()
	if waypoints.is_empty() or not boat.can_drive:
		return inp
	var n := waypoints.size()
	var pos := boat.global_position
	var best_i := current_index
	var best_d := INF
	for off in range(-2, 7):
		var idx := (current_index + off + n) % n
		var d2 := Vector2(pos.x - waypoints[idx].x, pos.z - waypoints[idx].z).length_squared()
		if d2 < best_d:
			best_d = d2
			best_i = idx
	current_index = best_i

	var aim_idx := (current_index + 3) % n
	var af := forwards[aim_idx]
	var ar := Vector3(-af.z, 0.0, af.x)
	var aim_pt := waypoints[aim_idx] + ar * base_lane
	var to_aim := aim_pt - pos
	to_aim.y = 0.0
	to_aim = to_aim.normalized() if to_aim.length_squared() > 0.001 else Vector3.FORWARD

	var fwd := boat.get_forward_dir()
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
	var right := Vector3(-fwd.z, 0.0, fwd.x)

	var angle := atan2(right.dot(to_aim), fwd.dot(to_aim))
	inp.steer = clampf(angle * 2.2, -1.0, 1.0)
	inp.drift = absf(angle) > 0.45 and boat.current_speed > 20.0
	inp.throttle = skill_factor * (0.72 if absf(angle) > 0.85 else 1.0)
	return inp
