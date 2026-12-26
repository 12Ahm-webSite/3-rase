class_name PlayerConfig
extends RefCounted

## Persistent player racing configuration:
## Features Void Lord & Moridah, each with their own UNIQUE custom 3D Car, Boat, and Plane!

const SAVE_PATH := "user://3rase_config.cfg"

const CHARACTERS := [
	{
		"id": "void_lord",
		"name": "Void Lord",
		"model_path": "res://assets/characters/void_lord/void_lord.glb",
		"vest": Color(0.36, 0.18, 0.62),
		"helmet": Color(0.24, 0.14, 0.48),
	},
	{
		"id": "moridah",
		"name": "Moridah",
		"model_path": "res://assets/characters/moridah/moridah.glb",
		"vest": Color(0.08, 0.46, 0.44),
		"helmet": Color(0.06, 0.34, 0.32),
	},
	{
		"id": "mr_b",
		"name": "Mr. B",
		"model_path": "res://assets/characters/mr_b/mr_b.glb",
		"vest": Color(0.95, 0.96, 0.98),
		"helmet": Color(0.06, 0.06, 0.08),
	},
	{
		"id": "ak",
		"name": "AK",
		"model_path": "res://assets/characters/ak/ak.glb",
		"vest": Color(0.10, 0.10, 0.12),
		"helmet": Color(0.86, 0.25, 0.05),
	},
	{
		"id": "mr_shosho",
		"name": "Mr. Shosho",
		"model_path": "res://assets/characters/mr_shosho/mr_shosho.glb",
		"vest": Color(0.06, 0.07, 0.08),
		"helmet": Color(0.04, 0.30, 0.16),
	},
]

const LAND_VEHICLES := [
	{
		"id": "buggy_01",
		"name": "Buggy 01 • Void",
		"model_path": "res://assets/vehicles/land/buggy_01/buggy_01.glb",
		"color": Color(0.90, 0.16, 0.16),
	},
	{
		"id": "moridah_gt",
		"name": "Moridah GT",
		"model_path": "res://assets/vehicles/land/moridah_buggy.glb",
		"color": Color(0.06, 0.56, 0.52),
	},
	{
		"id": "mrb_sclass",
		"name": "Mr. B S-Class",
		"model_path": "res://assets/vehicles/land/mrb_sclass.glb",
		"color": Color(0.04, 0.045, 0.055),
	},
	{
		"id": "ak_supra",
		"name": "AK Supra MK-4",
		"model_path": "res://assets/vehicles/land/ak_supra.glb",
		"color": Color(0.86, 0.25, 0.05),
	},
	{
		"id": "shosho_lotus",
		"name": "Shosho Lotus",
		"model_path": "res://assets/vehicles/land/shosho_lotus.glb",
		"color": Color(0.04, 0.30, 0.16),
	},
]

const SEA_VEHICLES := [
	{
		"id": "boat_01",
		"name": "Void Wave (Catamaran)",
		"model_path": "res://assets/vehicles/sea/boat_01_void_wave.glb",
		"color": Color(0.38, 0.18, 0.66),
	},
	{
		"id": "moridah_torpedo",
		"name": "Moridah Torpedo (V-Hull)",
		"model_path": "res://assets/vehicles/sea/moridah_boat.glb",
		"color": Color(0.06, 0.56, 0.52),
	},
	{
		"id": "mrb_yacht",
		"name": "Mr. B Yacht (Teak)",
		"model_path": "res://assets/vehicles/sea/mrb_boat.glb",
		"color": Color(0.04, 0.06, 0.12),
	},
	{
		"id": "ak_airboat",
		"name": "AK Airboat (Fan)",
		"model_path": "res://assets/vehicles/sea/ak_airboat.glb",
		"color": Color(0.86, 0.25, 0.05),
	},
	{
		"id": "shosho_trimaran",
		"name": "Shosho Trimaran (Foil)",
		"model_path": "res://assets/vehicles/sea/shosho_boat.glb",
		"color": Color(0.04, 0.30, 0.16),
	},
]

const AIR_VEHICLES := [
	{
		"id": "plane_01",
		"name": "Void Striker",
		"model_path": "res://assets/vehicles/air/plane_01_void_striker.glb",
		"color": Color(0.38, 0.19, 0.66),
	},
	{
		"id": "moridah_falcon",
		"name": "Moridah Falcon (Delta)",
		"model_path": "res://assets/vehicles/air/moridah_plane.glb",
		"color": Color(0.06, 0.56, 0.52),
	},
	{
		"id": "mrb_horizon",
		"name": "Mr. B Horizon (Fwd-Swept)",
		"model_path": "res://assets/vehicles/air/mrb_plane.glb",
		"color": Color(0.94, 0.95, 0.97),
	},
	{
		"id": "ak_corsair",
		"name": "AK Corsair (Gull-Wing)",
		"model_path": "res://assets/vehicles/air/ak_plane.glb",
		"color": Color(0.10, 0.11, 0.13),
	},
	{
		"id": "shosho_ringwing",
		"name": "Shosho Ring-Wing",
		"model_path": "res://assets/vehicles/air/shosho_plane.glb",
		"color": Color(0.04, 0.30, 0.16),
	},
]

static var selected_char: int = 0
static var selected_land: int = 0
static var selected_sea: int = 0
static var selected_air: int = 0
static var _loaded: bool = false


static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) == OK:
		selected_char = clampi(int(cf.get_value("player", "char", 0)), 0, CHARACTERS.size() - 1)
		selected_land = clampi(int(cf.get_value("player", "land", 0)), 0, LAND_VEHICLES.size() - 1)
		selected_sea = clampi(int(cf.get_value("player", "sea", 0)), 0, SEA_VEHICLES.size() - 1)
		selected_air = clampi(int(cf.get_value("player", "air", 0)), 0, AIR_VEHICLES.size() - 1)


static func save_config() -> void:
	var cf := ConfigFile.new()
	cf.set_value("player", "char", selected_char)
	cf.set_value("player", "land", selected_land)
	cf.set_value("player", "sea", selected_sea)
	cf.set_value("player", "air", selected_air)
	cf.save(SAVE_PATH)


static func get_character() -> Dictionary:
	ensure_loaded()
	return CHARACTERS[selected_char]


static func get_land_vehicle() -> Dictionary:
	ensure_loaded()
	return LAND_VEHICLES[selected_land]


static func get_sea_vehicle() -> Dictionary:
	ensure_loaded()
	return SEA_VEHICLES[selected_sea]


static func get_air_vehicle() -> Dictionary:
	ensure_loaded()
	return AIR_VEHICLES[selected_air]
