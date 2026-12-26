class_name RaceManager
extends Node

## Manages race lifecycle, countdown, checkpoint/lap progression, live positions, and SFX cues.

signal countdown_tick(label_text: String)
signal race_started()
signal player_toast(message: String)
signal player_item_changed(item: WeaponTypes.Item)
signal race_finished(ordered_racers: Array)

enum State { IDLE, COUNTDOWN, RACING, FINISHED }

var state: State = State.IDLE
var race_time: float = 0.0
var total_laps: int = 3
var racers: Array[RacerController] = []
var player_racer: RacerController
var track: TrackBase
var sfx: RaceSFX

var _cp_manager := CheckpointManager.new()
var _countdown_timer: float = 0.0
var _last_countdown_int: int = -1
var _vehicle_to_racer: Dictionary = {}


func _ready() -> void:
	sfx = RaceSFX.new()
	sfx.name = "RaceSFX"
	add_child(sfx)


func setup_race(p_track: TrackBase, p_racers: Array[RacerController]) -> void:
	track = p_track
	racers = p_racers
	total_laps = track.total_laps
	_cp_manager.setup(track.get_checkpoint_count(), total_laps)

	_vehicle_to_racer.clear()
	for r in racers:
		r.all_racers_ref = racers
		_vehicle_to_racer[r.vehicle] = r
		if r.is_player:
			player_racer = r
			if not r.vehicle.boost_started.is_connected(_on_player_boost):
				r.vehicle.boost_started.connect(_on_player_boost)
			if not r.respawned_on_track.is_connected(_on_player_respawned):
				r.respawned_on_track.connect(_on_player_respawned)
			if not r.item_changed.is_connected(_on_player_item_changed):
				r.item_changed.connect(_on_player_item_changed)
			if not r.combat_event.is_connected(_on_player_combat_event):
				r.combat_event.connect(_on_player_combat_event)

	if not track.checkpoint_crossed.is_connected(_on_checkpoint_crossed):
		track.checkpoint_crossed.connect(_on_checkpoint_crossed)
	if not track.boost_pad_hit.is_connected(_on_boost_pad_hit):
		track.boost_pad_hit.connect(_on_boost_pad_hit)

	restart_race()


func restart_race() -> void:
	race_time = 0.0
	state = State.COUNTDOWN
	_countdown_timer = 3.2
	_last_countdown_int = -1

	for i in range(racers.size()):
		var slot := track.get_start_slot(i)
		racers[i].reset_for_race(slot)
	PositionManager.update_positions(racers, track)


func _process(delta: float) -> void:
	match state:
		State.COUNTDOWN:
			_countdown_timer -= delta
			var count_num := int(ceilf(_countdown_timer))
			if count_num != _last_countdown_int and count_num >= 1 and count_num <= 3:
				_last_countdown_int = count_num
				countdown_tick.emit(str(count_num))
				if sfx:
					sfx.play_countdown(false)
			if _countdown_timer <= 0.0:
				state = State.RACING
				for r in racers:
					r.set_can_drive(true)
				countdown_tick.emit("GO!")
				if sfx:
					sfx.play_countdown(true)
				race_started.emit()
		State.RACING:
			race_time += delta
			PositionManager.update_positions(racers, track)
			if sfx and player_racer and player_racer.vehicle:
				sfx.update_engine(
					player_racer.vehicle.get_speed_ratio(),
					player_racer.vehicle.boost_timer > 0.0,
					player_racer.vehicle.is_drifting
				)
		State.FINISHED:
			race_time += delta


func _on_checkpoint_crossed(vehicle: VehicleBase, cp_index: int) -> void:
	if state != State.RACING:
		return
	var racer: RacerController = _vehicle_to_racer.get(vehicle, null)
	if racer == null:
		return

	var res := _cp_manager.try_advance(racer, cp_index)
	if not res["advanced"]:
		return

	if res["shortcut_used"] and racer.is_player:
		player_toast.emit("SHORTCUT!")

	if res["finished"]:
		racer.finish_time = race_time
		var ordered := PositionManager.update_positions(racers, track)
		if racer.is_player:
			state = State.FINISHED
			if sfx:
				sfx.play_lap()
			race_finished.emit(ordered)
	elif res["lap_completed"] and racer.is_player:
		if sfx:
			sfx.play_lap()
		if racer.lap == total_laps:
			player_toast.emit("FINAL LAP!")
		else:
			player_toast.emit("LAP %d / %d" % [racer.lap, total_laps])


func _on_boost_pad_hit(vehicle: VehicleBase, power: float, _fwd: Vector3) -> void:
	var racer: RacerController = _vehicle_to_racer.get(vehicle, null)
	if racer != null and racer.is_player:
		if power >= 1.9:
			player_toast.emit("OASIS JUMP BOOST!")
		else:
			player_toast.emit("NITRO BOOST!")


func _on_player_boost(_dur: float) -> void:
	if sfx:
		sfx.play_boost(1.05)


func _on_player_respawned(_racer: RacerController) -> void:
	player_toast.emit("BACK ON TRACK")
	if sfx:
		sfx.play_respawn()


func _on_player_item_changed(_racer: RacerController, item: WeaponTypes.Item) -> void:
	player_item_changed.emit(item)
	if item != WeaponTypes.Item.NONE and sfx:
		sfx.play_lap()


func _on_player_combat_event(_racer: RacerController, msg: String) -> void:
	player_toast.emit(msg)
