extends SceneTree

## Headless self-check for CheckpointManager shortcut logic, lap wrap, and finish detection.

class FakeRacer extends Node:
	var lap: int = 1
	var checkpoint_index: int = 0
	var finished: bool = false


func _init() -> void:
	var cm := CheckpointManager.new()
	cm.setup(12, 2)
	var r := FakeRacer.new()

	# Cannot wrap finish line immediately from CP 0
	var early := cm.try_advance(r, 0)
	assert(not early["advanced"], "Should reject early finish crossing")

	# Normal CP 1
	var c1 := cm.try_advance(r, 1)
	assert(c1["advanced"] and not c1["shortcut_used"] and r.checkpoint_index == 1)

	# Legal shortcut skip: CP 1 -> CP 4 (delta = 3 <= 4)
	var sc := cm.try_advance(r, 4)
	assert(sc["advanced"] and sc["shortcut_used"] and r.checkpoint_index == 4)

	# Reject huge bogus jump: CP 4 -> CP 10 (delta = 6 > 4)
	var bad := cm.try_advance(r, 10)
	assert(not bad["advanced"] and r.checkpoint_index == 4)

	# Advance to CP 8, then cross finish line -> Lap 2
	assert(cm.try_advance(r, 8)["advanced"])
	var lap2 := cm.try_advance(r, 0)
	assert(lap2["lap_completed"] and not lap2["finished"] and r.lap == 2)

	# Complete Lap 2 -> Finished!
	assert(cm.try_advance(r, 4)["advanced"])
	assert(cm.try_advance(r, 8)["advanced"])
	var fin := cm.try_advance(r, 0)
	assert(fin["finished"] and r.finished)

	print("SELF_CHECK_PASSED: CheckpointManager shortcut & lap rules verified.")
	r.free()
	quit(0)
