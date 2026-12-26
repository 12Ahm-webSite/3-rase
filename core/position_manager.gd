class_name PositionManager
extends RefCounted

## Computes real-time 1st..Nth rankings across all racers independent of vehicle type.


static func update_positions(racers: Array, track: Node) -> Array:
	var scored: Array = []
	for r in racers:
		var score: float = 0.0
		if r.finished:
			# Finished racers stay locked in finish order above unfinished racers.
			score = 1_000_000.0 - r.finish_time * 100.0
		else:
			var cp_count: int = maxi(1, track.get_checkpoint_count())
			var next_cp: int = (r.checkpoint_index + 1) % cp_count
			var next_pos: Vector3 = track.get_checkpoint_position(next_cp)
			var dist: float = r.vehicle.global_position.distance_to(next_pos)
			# Lap -> checkpoint -> inverse distance to next checkpoint
			score = float(r.lap) * 10000.0 + float(r.checkpoint_index) * 500.0 - clampf(dist, 0.0, 490.0)
		scored.append({"racer": r, "score": score})

	scored.sort_custom(func(a, b): return a["score"] > b["score"])
	var ordered: Array = []
	for i in range(scored.size()):
		var r = scored[i]["racer"]
		r.race_position = i + 1
		ordered.append(r)
	return ordered
