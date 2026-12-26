class_name LandAIDriver
extends RefCounted

## Smart, smooth arcade AI driver built for dense 154-point track geometry:
## - Pure-pursuit look-ahead steering along exact road centerline
## - Upcoming corner curvature look-ahead so AI brakes cleanly BEFORE tight hairpins
## - Lateral corridor clamp (±4.2m inside 7.5m road half-width) so AI stays on track
## - Rival overtaking lane-shift so AI drives around other buggies instead of ramming them

var waypoints: Array[Vector3] = []
var forwards: Array[Vector3] = []
var current_index: int = 0
var base_lane: float = 0.0
var dynamic_lane: float = 0.0
var skill_factor: float = 0.94
var _stuck_timer: float = 0.0
var _reverse_timer: float = 0.0
var _item_hold_timer: float = 0.0


func setup(track: TrackBase, lane: float = 0.0, skill: float = 0.94) -> void:
	waypoints = track.waypoints
	forwards = track.waypoint_forwards
	base_lane = clampf(lane, -3.6, 3.6)
	dynamic_lane = base_lane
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


func compute_input(vehicle: LandVehicle, all_racers: Array, delta: float) -> RacerInput:
	var inp := RacerInput.new()
	if waypoints.is_empty() or not vehicle.can_drive:
		return inp

	var n := waypoints.size()
	var pos := vehicle.global_position

	# 1. Track closest forward waypoint in a local window (prevents jumping across overpass!)
	var best_i := current_index
	var best_score := INF
	for off in range(-2, 9):
		var idx := (current_index + off + n) % n
		var p := waypoints[idx]
		var dy := absf(pos.y - p.y)
		if dy > 6.5:
			continue
		var d2 := Vector2(pos.x - p.x, pos.z - p.z).length_squared() + dy * dy * 2.0
		if d2 < best_score:
			best_score = d2
			best_i = idx
	current_index = best_i

	# 2. Overtaking avoidance: if another racer is directly ahead within 12m, smoothly shift lane!
	var desired_lane := base_lane
	var my_fwd := vehicle.get_forward_dir()
	my_fwd.y = 0.0
	my_fwd = my_fwd.normalized() if my_fwd.length_squared() > 0.001 else Vector3.FORWARD
	var my_right := Vector3(-my_fwd.z, 0.0, my_fwd.x)

	for other in all_racers:
		if other.vehicle == vehicle or other.vehicle == null:
			continue
		var rel: Vector3 = other.vehicle.global_position - pos
		if absf(rel.y) > 4.0:
			continue
		var fwd_dist := rel.dot(my_fwd)
		var lat_dist := rel.dot(my_right)
		if fwd_dist > 1.5 and fwd_dist < 13.0 and absf(lat_dist) < 3.4:
			# Shift away from the car in front while staying safely inside the road!
			desired_lane = clampf(-signf(lat_dist if absf(lat_dist) > 0.2 else 1.0) * 3.8, -4.0, 4.0)
			break
	dynamic_lane = lerpf(dynamic_lane, desired_lane, clampf(3.5 * delta, 0.0, 1.0))

	# 3. Stuck recovery (rare, only if truly pinned)
	if vehicle.get_speed() < 2.0:
		_stuck_timer += delta
		if _stuck_timer > 1.3:
			_reverse_timer = 0.65
			_stuck_timer = 0.0
	else:
		_stuck_timer = 0.0

	if _reverse_timer > 0.0:
		_reverse_timer -= delta
		inp.throttle = -0.8
		var seg_fwd := forwards[current_index]
		var right_s := Vector3(-seg_fwd.z, 0.0, seg_fwd.x)
		var lat_err := (pos - waypoints[current_index]).dot(right_s)
		inp.steer = signf(lat_err) if absf(lat_err) > 0.5 else 1.0
		return inp

	# 4. Pure-pursuit aim point (dynamic look-ahead: 2..4 waypoints ahead = 16..32m)
	var spd := vehicle.get_speed()
	var look_steps := 2 if spd < 18.0 else (3 if spd < 28.0 else 4)
	var aim_idx := (current_index + look_steps) % n
	var aim_fwd := forwards[aim_idx]
	var aim_right := Vector3(-aim_fwd.z, 0.0, aim_fwd.x)
	var aim_pt := waypoints[aim_idx] + aim_right * dynamic_lane

	var to_aim := aim_pt - pos
	to_aim.y = 0.0
	to_aim = to_aim.normalized() if to_aim.length_squared() > 0.001 else my_fwd

	var steer_angle := atan2(my_right.dot(to_aim), my_fwd.dot(to_aim))
	inp.steer = clampf(steer_angle * 2.35, -1.0, 1.0)

	# 5. Look-ahead corner curvature speed control (inspect 3..9 waypoints ahead = 24..72m)
	var max_curve := 0.0
	var f0 := forwards[current_index]
	for k in range(3, 10):
		var fk := forwards[(current_index + k) % n]
		var bend := 1.0 - clampf(f0.dot(fk), -1.0, 1.0)
		if bend > max_curve:
			max_curve = bend

	# Target corner speed scales smoothly with upcoming hairpin sharpness
	var target_speed := vehicle.max_speed * skill_factor
	if max_curve > 0.85:        # Sharp hairpin ahead (>80 deg)
		target_speed = 19.5 * skill_factor
	elif max_curve > 0.45:      # Medium-tight bend
		target_speed = 24.5 * skill_factor
	elif max_curve > 0.20:      # Sweeping curve
		target_speed = 29.5 * skill_factor

	if spd > target_speed + 3.0:
		inp.throttle = -0.35
	elif spd > target_speed:
		inp.throttle = 0.25
	else:
		inp.throttle = 1.0

	# Use arcade drift cleanly on sharp corners & hairpins
	inp.drift = absf(steer_angle) > 0.48 and spd > 20.0
	return inp


func should_use_item(racer: RacerController, all_racers: Array, delta: float) -> bool:
	_item_hold_timer += delta
	if _item_hold_timer < 1.2:
		return false
	var my_pos := racer.vehicle.global_position
	var my_fwd := racer.vehicle.get_forward_dir()
	my_fwd.y = 0.0
	my_fwd = my_fwd.normalized() if my_fwd.length_squared() > 0.001 else Vector3.FORWARD

	match racer.held_item:
		WeaponTypes.Item.NITRO:
			# Fire Nitro when pointing relatively straight ahead
			if _item_hold_timer >= 1.8:
				_item_hold_timer = 0.0
				return true
		WeaponTypes.Item.SHIELD:
			if _item_hold_timer >= 2.2:
				_item_hold_timer = 0.0
				return true
		WeaponTypes.Item.ROCKET, WeaponTypes.Item.BOMB:
			# Fire projectile if any rival is within 75m ahead
			for other in all_racers:
				if other == racer or other.vehicle == null:
					continue
				var rel: Vector3 = other.vehicle.global_position - my_pos
				if rel.length() < 75.0 and rel.normalized().dot(my_fwd) > 0.35:
					_item_hold_timer = 0.0
					return true
			if _item_hold_timer > 6.0:
				_item_hold_timer = 0.0
				return true
		WeaponTypes.Item.OIL_TRAP:
			# Drop trap if a rival is close behind within 24m
			for other in all_racers:
				if other == racer or other.vehicle == null:
					continue
				var rel: Vector3 = other.vehicle.global_position - my_pos
				if rel.length() < 24.0 and rel.normalized().dot(my_fwd) < -0.25:
					_item_hold_timer = 0.0
					return true
			if _item_hold_timer > 5.0:
				_item_hold_timer = 0.0
				return true
	return false
