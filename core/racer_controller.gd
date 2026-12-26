class_name RacerController
extends Node3D

## Composes one racer: owns persistent race state (lap, checkpoint, position, character,
## held weapon, and shield) independently from VehicleBase so Mixed Race can swap vehicles cleanly.

signal respawned_on_track(racer: RacerController)
signal item_changed(racer: RacerController, item: WeaponTypes.Item)
signal combat_event(racer: RacerController, message: String)

var racer_name: String = "Void Lord"
var is_player: bool = false
var lap: int = 1
var checkpoint_index: int = 0
var race_position: int = 1
var finished: bool = false
var finish_time: float = 0.0
var is_off_track_now: bool = false
var is_wrong_way: bool = false

var held_item: WeaponTypes.Item = WeaponTypes.Item.NONE
var shield_timer: float = 0.0

var vehicle: LandVehicle
var driver: VoidLordDriver
var ai_driver: LandAIDriver
var track_ref: TrackBase
var all_racers_ref: Array = []
var projectiles_root: Node3D

var _respawn_cooldown: float = 0.0
var _off_track_timer: float = 0.0
var _wrong_way_timer: float = 0.0
var _prev_use_item: bool = false


func setup(
	p_name: String,
	p_is_player: bool,
	p_track: TrackBase,
	body_color: Color,
	vest_color: Color,
	lane_offset: float = 0.0,
	ai_skill: float = 0.94,
	veh_model_path: String = "",
	driver_model_path: String = ""
) -> void:
	racer_name = p_name
	is_player = p_is_player
	track_ref = p_track
	name = p_name.replace(" ", "_")

	vehicle = LandVehicle.new()
	vehicle.name = "Vehicle"
	if not veh_model_path.is_empty():
		vehicle.model_path = veh_model_path
	add_child(vehicle)
	if not p_is_player or veh_model_path.is_empty() or veh_model_path.contains("buggy_01"):
		vehicle.set_body_color(body_color)

	driver = VoidLordDriver.new()
	driver.name = "Driver"
	if not driver_model_path.is_empty():
		driver.model_path = driver_model_path
	var seat := vehicle.get_driver_seat()
	if seat != null:
		seat.add_child(driver)
	else:
		driver.position = Vector3(0.0, 0.72, 0.08)
		vehicle.add_child(driver)
	if not p_is_player:
		driver.set_tint_variant(vest_color)

	if not is_player:
		ai_driver = LandAIDriver.new()
		ai_driver.setup(track_ref, lane_offset, ai_skill)


func reset_for_race(slot_pose: Dictionary) -> void:
	lap = 1
	checkpoint_index = 0
	finished = false
	finish_time = 0.0
	held_item = WeaponTypes.Item.NONE
	shield_timer = 0.0
	_off_track_timer = 0.0
	_wrong_way_timer = 0.0
	is_wrong_way = false
	_prev_use_item = false
	is_off_track_now = false
	vehicle.can_drive = false
	vehicle.reset_to_pose(slot_pose["pos"], slot_pose["fwd"])
	if ai_driver != null:
		ai_driver.sync_to_position(slot_pose["pos"])
	item_changed.emit(self, held_item)


func grant_item(item: WeaponTypes.Item) -> bool:
	if held_item != WeaponTypes.Item.NONE or item == WeaponTypes.Item.NONE:
		return false
	held_item = item
	item_changed.emit(self, held_item)
	if is_player:
		combat_event.emit(self, "GOT %s!" % WeaponTypes.get_display_name(item))
	return true


func use_held_item() -> void:
	if held_item == WeaponTypes.Item.NONE or vehicle == null or not vehicle.can_drive:
		return
	var item := held_item
	held_item = WeaponTypes.Item.NONE
	item_changed.emit(self, held_item)

	var fwd := vehicle.get_forward_dir()
	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z).normalized()

	match item:
		WeaponTypes.Item.NITRO:
			vehicle.apply_boost(1.44, 1.85)
			if is_player:
				combat_event.emit(self, "NITRO TURBO!")
		WeaponTypes.Item.SHIELD:
			shield_timer = 4.5
			vehicle.set_shield_active(true)
			if is_player:
				combat_event.emit(self, "SHIELD UP!")
		WeaponTypes.Item.ROCKET:
			_fire_rocket(flat_fwd)
		WeaponTypes.Item.BOMB:
			_throw_bomb(flat_fwd)
		WeaponTypes.Item.OIL_TRAP:
			_drop_oil_trap(flat_fwd)


func receive_hit(source_name: String) -> bool:
	## Returns true if the Void Shield blocked the attack.
	if shield_timer > 0.0:
		shield_timer = 0.0
		if vehicle:
			vehicle.set_shield_active(false)
		if is_player:
			combat_event.emit(self, "SHIELD BLOCKED %s!" % source_name)
		return true
	if vehicle:
		vehicle.trigger_spinout(1.05)
	if is_player:
		combat_event.emit(self, "HIT BY %s!" % source_name)
	return false


func _fire_rocket(flat_fwd: Vector3) -> void:
	var host: Node = projectiles_root if projectiles_root != null else get_parent()
	if host == null:
		return
	var target := _find_best_target()
	var rocket := HomingRocket.new()
	host.add_child(rocket)
	rocket.setup(self, target, vehicle.global_position + flat_fwd * 3.0 + Vector3(0.0, 1.0, 0.0), flat_fwd)
	rocket.impacted.connect(func(_rk, victim: RacerController, blocked: bool):
		if is_player and victim != null:
			combat_event.emit(self, "BLOCKED!" if blocked else "DIRECT HIT!")
	)
	if is_player:
		combat_event.emit(self, "ROCKET LAUNCHED!")


func _throw_bomb(flat_fwd: Vector3) -> void:
	var host: Node = projectiles_root if projectiles_root != null else get_parent()
	if host == null:
		return
	var bomb := VoidBomb.new()
	host.add_child(bomb)
	bomb.setup(self, vehicle.global_position + flat_fwd * 2.8 + Vector3(0.0, 1.35, 0.0), flat_fwd, vehicle.get_speed())
	bomb.impacted.connect(func(_b, victim: RacerController, blocked: bool):
		if is_player and victim != null:
			combat_event.emit(self, "BLOCKED!" if blocked else "BOOM! DIRECT HIT!")
	)
	if is_player:
		combat_event.emit(self, "BOMB THROWN!")


func _drop_oil_trap(flat_fwd: Vector3) -> void:
	var host: Node = projectiles_root if projectiles_root != null else get_parent()
	if host == null:
		return
	var trap := OilTrap.new()
	host.add_child(trap)
	trap.setup(self, vehicle.global_position - flat_fwd * 3.4)
	if is_player:
		combat_event.emit(self, "TRAP DROPPED!")


func _find_best_target() -> RacerController:
	var best: RacerController = null
	var best_dist := INF
	for other in all_racers_ref:
		if other == self or other.vehicle == null:
			continue
		var d := vehicle.global_position.distance_to(other.vehicle.global_position)
		# Prefer racers ranked ahead of us, falling back to nearest rival
		if other.race_position < race_position and d < best_dist:
			best_dist = d
			best = other
	if best == null:
		for other in all_racers_ref:
			if other == self or other.vehicle == null:
				continue
			var d := vehicle.global_position.distance_to(other.vehicle.global_position)
			if d < best_dist:
				best_dist = d
				best = other
	return best


func set_can_drive(allowed: bool) -> void:
	if vehicle != null:
		vehicle.can_drive = allowed


func respawn_nearest_road() -> void:
	if track_ref == null or vehicle == null:
		return
	var pose := track_ref.get_nearest_road_pose(vehicle.global_position)
	vehicle.reset_to_pose(pose["pos"], pose["fwd"])
	_off_track_timer = 0.0
	is_off_track_now = false
	if ai_driver != null:
		ai_driver.sync_to_position(pose["pos"])
	respawned_on_track.emit(self)


func _physics_process(delta: float) -> void:
	if vehicle == null:
		return
	if _respawn_cooldown > 0.0:
		_respawn_cooldown -= delta
	if shield_timer > 0.0:
		shield_timer = maxf(0.0, shield_timer - delta)
		if shield_timer <= 0.0:
			vehicle.set_shield_active(false)

	var inp: RacerInput
	if is_player and not finished:
		inp = RacerInput.from_player()
		if inp.respawn and _respawn_cooldown <= 0.0 and vehicle.can_drive:
			_respawn_cooldown = 1.0
			respawn_nearest_road()
		if inp.use_item and not _prev_use_item:
			use_held_item()
		_prev_use_item = inp.use_item
	elif ai_driver != null:
		inp = ai_driver.compute_input(vehicle, all_racers_ref, delta)
		if held_item != WeaponTypes.Item.NONE and ai_driver.should_use_item(self, all_racers_ref, delta):
			use_held_item()
	else:
		inp = RacerInput.new()

	vehicle.apply_input(inp, delta)
	if driver != null:
		driver.update_driving_anim(vehicle.get_steer_amount(), delta)

	if vehicle.can_drive and track_ref != null:
		# Live wrong-way detection against nearest track waypoint forward vector
		var pose := track_ref.get_nearest_road_pose(vehicle.global_position)
		var track_fwd: Vector3 = pose["fwd"]
		var v_fwd := vehicle.get_forward_dir()
		v_fwd.y = 0.0
		if v_fwd.length_squared() > 0.001 and track_fwd.length_squared() > 0.001:
			var facing_wrong := v_fwd.normalized().dot(track_fwd.normalized()) < -0.35
			if facing_wrong:
				_wrong_way_timer += delta
			else:
				_wrong_way_timer = maxf(0.0, _wrong_way_timer - delta * 2.5)
			is_wrong_way = _wrong_way_timer >= 0.40
		else:
			is_wrong_way = false

		is_off_track_now = track_ref.is_off_track(vehicle.global_position)
		if is_off_track_now:
			_off_track_timer += delta
			if _off_track_timer >= 0.85 and _respawn_cooldown <= 0.0:
				_respawn_cooldown = 1.2
				respawn_nearest_road()
		else:
			_off_track_timer = maxf(0.0, _off_track_timer - delta * 2.0)
