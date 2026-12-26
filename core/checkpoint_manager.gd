class_name CheckpointManager
extends RefCounted

## Validates checkpoint progression and lap counts while allowing legal track shortcuts.
## A racer can advance up to `max_shortcut_skip` checkpoints ahead in one crossing.

var total_checkpoints: int = 12
var total_laps: int = 3
var max_shortcut_skip: int = 4  # Lets Oasis Jump, Crystal Tunnel, and Cliff Ridge skip corners cleanly


func setup(checkpoint_count: int, laps: int) -> void:
	total_checkpoints = maxi(checkpoint_count, 2)
	total_laps = maxi(laps, 1)


func try_advance(racer: Node, cp_index: int) -> Dictionary:
	## Returns {"advanced": bool, "lap_completed": bool, "finished": bool, "shortcut_used": bool}
	var out := {"advanced": false, "lap_completed": false, "finished": false, "shortcut_used": false}
	if racer.finished:
		return out

	var expected: int = (racer.checkpoint_index + 1) % total_checkpoints
	var delta_cp: int = (cp_index - racer.checkpoint_index + total_checkpoints) % total_checkpoints

	# Crossing Finish Line (cp 0) after passing at least 65% of the track completes a lap.
	if cp_index == 0 and racer.checkpoint_index >= int(total_checkpoints * 0.65):
		racer.checkpoint_index = 0
		racer.lap += 1
		out["advanced"] = true
		out["lap_completed"] = true
		if racer.lap > total_laps:
			racer.finished = true
			out["finished"] = true
		return out

	# Normal forward progression or legal shortcut jump ahead (never wrapping across finish line early).
	if delta_cp >= 1 and delta_cp <= max_shortcut_skip and (racer.checkpoint_index + delta_cp) < total_checkpoints:
		racer.checkpoint_index = cp_index
		out["advanced"] = true
		out["shortcut_used"] = delta_cp > 1 and cp_index != expected
		return out

	return out
