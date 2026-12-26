class_name WeaponTypes
extends RefCounted

## Modular item/weapon catalog shared across Land, Air, and Sea environments.
## Balanced so EVERY position gets fun throwable/offensive weapons (Bomb & Rocket)!

enum Item { NONE, NITRO, ROCKET, BOMB, SHIELD, OIL_TRAP }


static func get_display_name(item: Item) -> String:
	match item:
		Item.NITRO: return "NITRO"
		Item.ROCKET: return "ROCKET"
		Item.BOMB: return "BOMB"
		Item.SHIELD: return "SHIELD"
		Item.OIL_TRAP: return "TRAP"
		_: return ""


static func get_color(item: Item) -> Color:
	match item:
		Item.NITRO: return Color(0.25, 0.92, 1.0)
		Item.ROCKET: return Color(1.0, 0.34, 0.16)
		Item.BOMB: return Color(0.84, 0.32, 1.0)
		Item.SHIELD: return Color(0.42, 0.76, 1.0)
		Item.OIL_TRAP: return Color(1.0, 0.78, 0.14)
		_: return Color(0.6, 0.65, 0.75)


static func roll_for_position(race_pos: int, total_racers: int, rng: RandomNumberGenerator) -> Item:
	## Even 1st place can now throw Void Bombs and Rockets — pure arcade combat fun!
	var r := rng.randf()
	if race_pos <= 1:
		if r < 0.28: return Item.BOMB
		if r < 0.48: return Item.ROCKET
		if r < 0.70: return Item.OIL_TRAP
		if r < 0.88: return Item.SHIELD
		return Item.NITRO
	elif race_pos >= total_racers:
		if r < 0.42: return Item.ROCKET
		if r < 0.72: return Item.NITRO
		if r < 0.92: return Item.BOMB
		return Item.SHIELD
	else:
		if r < 0.32: return Item.ROCKET
		if r < 0.58: return Item.BOMB
		if r < 0.78: return Item.NITRO
		if r < 0.90: return Item.SHIELD
		return Item.OIL_TRAP
