class_name MixedRacer
extends Node3D

## Signature 3rase Mixed-Race Controller:
## Owns persistent race state (lap, checkpoint, position, held weapon, shield) across
## seamless live swaps between LandVehicle (Buggy), SeaVehicle (Boat), and AirVehicle (Plane)!

signal mode_changed(racer: MixedRacer, new_mode: String)
signal item_changed(racer: MixedRacer, item: WeaponTypes.Item)
signal combat_event(racer: MixedRacer, message: String)

var racer_name: String = "Void Lord"
var is_player: bool = false
var lap: int = 1
var checkpoint_index: int = 0
var race_position: int = 1
var finished: bool = false
var finish_time: float = 0.0
var active_mode: String = "land"

var held_item: WeaponTypes.Item = WeaponTypes.Item.NONE
var shield_timer: float = 0.0

var land_veh: LandVehicle
var sea_veh: SeaVehicle
var air_veh: AirVehicle
var active_vehicle: VehicleBase
var driver: VoidLordDriver
var track_ref: MixedTrack
var all_racers_ref: Array = []
var projectiles_root: Node3D

var _ai_idx: int = 0
var _ai_lane: float = 0.0
var _ai_skill: float = 0.94
var _transition_cooldown: float = 0.0
var _prev_use_item: bool = false
var _ai_item_timer: float = 0.0


func setup(
	p_name: String,
	p_is_player: bool,
	p_track: MixedTrack,
	body_color: Color,
	lane: float = 0.0,
	skill: float = 0.94,
	land_path: String = "",
	sea_path: String = "",
	air_path: String = "",
	driver_path: String = ""
) -> void:
	racer_name = p_name
	is_player = p_is_player
	track_ref = p_track
	_ai_lane = lane
	_ai_skill = skill
	name = p_name.replace(" ", "_")

	land_veh = LandVehicle.new()
	land_veh.name = "LandBuggy"
	if not land_path.is_empty():
		land_veh.model_path = land_path
	add_child(land_veh)
	if not p_is_player or land_path.is_empty() or land_path.contains("buggy_01"):
		land_veh.set_body_color(body_color)

	sea_veh = SeaVehicle.new()
	sea_veh.name = "SeaBoat"
	if not sea_path.is_empty():
		sea_veh.model_path = sea_path
	add_child(sea_veh)
	if not p_is_player or sea_path.is_empty() or sea_path.contains("boat_01"):
		sea_veh.set_body_color(body_color)

	air_veh = AirVehicle.new()
	air_veh.name = "AirPlane"
	if not air_path.is_empty():
		air_veh.model_path = air_path
	add_child(air_veh)
	if not p_is_player or air_path.is_empty() or air_path.contains("plane_01"):
		air_veh.set_body_color(body_color)

	driver = VoidLordDriver.new()
	driver.name = "VoidLord"
	driver.wear_glossy_helmet = true
	if not driver_path.is_empty():
		driver.model_path = driver_path
	land_veh.add_child(driver)

	active_vehicle = land_veh
	_apply_mode_visibility("land")


func _apply_mode_visibility(mode: String) -> void:
	var map := {"land": land_veh, "sea": sea_veh, "air": air_veh}
	for k in map.keys():
		var v: VehicleBase = map[k]
		var on: bool = (k == mode)
		v.visible = on
		v.collision_layer = 1 if on else 0
		v.collision_mask = 1 if on else 0
		v.set_physics_process(on)
		if on and v.has_method("set_shield_active"):
			v.set_shield_active(shield_timer > 0.0)
	active_vehicle = map[mode]

	if driver and active_vehicle:
		var seat := active_vehicle.get_driver_seat()
		var target_parent: Node = seat if seat != null else active_vehicle
		if driver.get_parent() != target_parent:
			if driver.get_parent() != null:
				driver.get_parent().remove_child(driver)
			target_parent.add_child(driver)
		driver.position = Vector3.ZERO
		driver.rotation = Vector3.ZERO


func reset_for_race(slot_pose: Dictionary) -> void:
	lap = 1
	checkpoint_index = 0
	finished = false
	finish_time = 0.0
	held_item = WeaponTypes.Item.NONE
	shield_timer = 0.0
	active_mode = "land"
	_ai_idx = 0
	_transition_cooldown = 0.0
	_prev_use_item = false
	_apply_mode_visibility("land")
	land_veh.reset_to_pose(slot_pose["pos"], slot_pose["fwd"])
	land_veh.can_drive = true
	item_changed.emit(self, held_item)


func switch_mode(target_mode: String, portal_pos: Vector3, portal_fwd: Vector3) -> void:
	if target_mode == active_mode or _transition_cooldown > 0.0:
		return
	if not target_mode in ["land", "sea", "air"]:
		return
	_transition_cooldown = 1.6
	active_mode = target_mode
	_apply_mode_visibility(target_mode)

	var spawn_pos := portal_pos
	if target_mode == "sea":
		spawn_pos.y = 0.9
	elif target_mode == "air":
		spawn_pos.y = maxf(portal_pos.y, 26.0)
	else:
		spawn_pos.y = 6.2

	active_vehicle.reset_to_pose(spawn_pos, portal_fwd)
	active_vehicle.can_drive = true
	active_vehicle.apply_boost(1.38, 1.4)
	mode_changed.emit(self, target_mode)


func grant_item(item: WeaponTypes.Item) -> bool:
	if held_item != WeaponTypes.Item.NONE or item == WeaponTypes.Item.NONE:
		return false
	held_item = item
	item_changed.emit(self, held_item)
	if is_player:
		combat_event.emit(self, "GOT %s!" % WeaponTypes.get_display_name(item))
	return true


func use_held_item() -> void:
	if held_item == WeaponTypes.Item.NONE or active_vehicle == null or not active_vehicle.can_drive:
		return
	var item := held_item
	held_item = WeaponTypes.Item.NONE
	item_changed.emit(self, held_item)

	var fwd := active_vehicle.get_forward_dir().normalized()
	var host: Node = projectiles_root if projectiles_root != null else get_parent()

	match item:
		WeaponTypes.Item.NITRO:
			active_vehicle.apply_boost(1.44, 1.85)
			if is_player: combat_event.emit(self, "NITRO TURBO!")
		WeaponTypes.Item.SHIELD:
			shield_timer = 4.5
			if active_vehicle.has_method("set_shield_active"):
				active_vehicle.set_shield_active(true)
			if is_player: combat_event.emit(self, "SHIELD UP!")
		WeaponTypes.Item.ROCKET:
			if host:
				var rocket := HomingRocket.new()
				host.add_child(rocket)
				rocket.setup(null, null, active_vehicle.global_position + fwd * 4.5 + Vector3(0.0, 1.0, 0.0), fwd)
				rocket.owner_racer = null
				if is_player: combat_event.emit(self, "ROCKET FIRED!")
		WeaponTypes.Item.BOMB:
			if host:
				var bomb := VoidBomb.new()
				host.add_child(bomb)
				bomb.setup(null, active_vehicle.global_position + fwd * 4.0 + Vector3(0.0, 1.4, 0.0), fwd, active_vehicle.current_speed)
				if is_player: combat_event.emit(self, "VOID BOMB THROWN!")
		WeaponTypes.Item.OIL_TRAP:
			if host:
				var trap := OilTrap.new()
				host.add_child(trap)
				trap.setup(null, active_vehicle.global_position - fwd * 4.2)
				if is_player: combat_event.emit(self, "TRAP DROPPED!")


func receive_hit(source_name: String) -> bool:
	if shield_timer > 0.0:
		shield_timer = 0.0
		if active_vehicle and active_vehicle.has_method("set_shield_active"):
			active_vehicle.set_shield_active(false)
		if is_player: combat_event.emit(self, "SHIELD BLOCKED %s!" % source_name)
		return true
	if active_vehicle and active_vehicle.has_method("trigger_spinout"):
		active_vehicle.trigger_spinout(1.0)
	if is_player: combat_event.emit(self, "HIT BY %s!" % source_name)
	return false


func set_wave_time(t: float) -> void:
	if sea_veh:
		sea_veh.wave_time = t


func _physics_process(delta: float) -> void:
	if _transition_cooldown > 0.0:
		_transition_cooldown -= delta
	if shield_timer > 0.0:
		shield_timer = maxf(0.0, shield_timer - delta)
		if shield_timer <= 0.0 and active_vehicle and active_vehicle.has_method("set_shield_active"):
			active_vehicle.set_shield_active(false)
	if active_vehicle == null:
		return

	# Guaranteed backup portal check so you can NEVER miss Sea->Air or Land->Sea transitions!
	if track_ref and _transition_cooldown <= 0.0:
		for pr in track_ref.portals:
			var tmode: String = pr["target_mode"]
			if tmode != active_mode and active_vehicle.global_position.distance_to(pr["pos"]) <= pr["radius"] + 12.0:
				switch_mode(tmode, pr["pos"], pr["fwd"])
				break

	var inp: RacerInput
	if is_player:
		inp = RacerInput.from_player()
		if inp.respawn and track_ref:
			var pose := track_ref.get_nearest_pose(active_vehicle.global_position)
			var mode: String = pose["stage"]
			if mode != active_mode:
				switch_mode(mode, pose["pos"], pose["fwd"])
			else:
				active_vehicle.reset_to_pose(pose["pos"] + Vector3(0, 1.2, 0), pose["fwd"])
		if inp.use_item and not _prev_use_item:
			use_held_item()
		_prev_use_item = inp.use_item
	else:
		inp = _compute_ai_input()
		if held_item != WeaponTypes.Item.NONE:
			_ai_item_timer += delta
			if _ai_item_timer >= 2.0:
				_ai_item_timer = 0.0
				use_held_item()

	active_vehicle.apply_input(inp, delta)
	if driver:
		var steer_v := 0.0
		if active_vehicle.has_method("get_steer_amount"):
			steer_v = active_vehicle.get_steer_amount()
		driver.update_driving_anim(steer_v, delta)


func _compute_ai_input() -> RacerInput:
	var inp := RacerInput.new()
	if track_ref == null or track_ref.waypoints.is_empty():
		return inp
	var n := track_ref.waypoints.size()
	var pos := active_vehicle.global_position

	var best_i := _ai_idx
	var best_d := INF
	for off in range(-2, 8):
		var idx := (_ai_idx + off + n) % n
		var d2 := pos.distance_squared_to(track_ref.waypoints[idx])
		if d2 < best_d:
			best_d = d2
			best_i = idx
	_ai_idx = best_i

	var look := 4 if active_mode == "air" else 3
	var aim_idx := (_ai_idx + look) % n
	var af := track_ref.waypoint_forwards[aim_idx]
	var ar := Vector3(-af.z, 0.0, af.x)
	var aim_pt := track_ref.waypoints[aim_idx] + ar * _ai_lane

	var fwd := active_vehicle.get_forward_dir()
	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z).normalized()
	var right := Vector3(-flat_fwd.z, 0.0, flat_fwd.x)
	var to_aim := (aim_pt - pos)
	var flat_aim := Vector3(to_aim.x, 0.0, to_aim.z).normalized()

	var yaw_err := atan2(right.dot(flat_aim), flat_fwd.dot(flat_aim))
	inp.steer = clampf(yaw_err * 2.3, -1.0, 1.0)
	inp.drift = absf(yaw_err) > 0.55 and active_vehicle.current_speed > 20.0

	if active_mode == "air":
		var desired_dir := to_aim.normalized()
		inp.throttle = clampf((desired_dir.y - fwd.y) * 2.8, -1.0, 1.0)
	else:
		inp.throttle = _ai_skill * (0.76 if absf(yaw_err) > 0.8 else 1.0)
	return inp
