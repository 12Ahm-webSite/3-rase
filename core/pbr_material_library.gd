class_name PBRMaterialLibrary
extends RefCounted

## Centralized stylized PBR material factory for 3rase (Godot 4.7 Mobile renderer).
## Uses seamless 512x512 Albedo / OpenGL Normal / Roughness maps generated in
## res://assets/materials/textures/, with world-space triplanar mapping on track
## surfaces so steep canyon cliffs and turns have zero UV stretching.

const TEX_DIR := "res://assets/materials/textures/"

static var _cache: Dictionary = {}
static var _water_mat: StandardMaterial3D


static func apply_to_node(root: Node) -> void:
	if root == null:
		return
	if root is MeshInstance3D:
		_apply_to_mesh(root as MeshInstance3D)
	for child in root.get_children():
		apply_to_node(child)


static func get_water_material() -> StandardMaterial3D:
	if _water_mat == null:
		_water_mat = get_material("M_OasisWater")
	return _water_mat


static func get_material(mat_name: String) -> StandardMaterial3D:
	if _cache.has(mat_name):
		return _cache[mat_name]
	var m := _build_material(mat_name)
	if m != null:
		m.resource_name = mat_name
		_cache[mat_name] = m
	return m


static func _apply_to_mesh(mi: MeshInstance3D) -> void:
	if mi.mesh == null:
		return
	for surf_idx in range(mi.mesh.get_surface_count()):
		var existing := mi.get_active_material(surf_idx)
		if existing == null:
			continue
		var pbr := get_material(existing.resource_name)
		if pbr != null:
			mi.set_surface_override_material(surf_idx, pbr)


static func _load_tex(file_name: String) -> Texture2D:
	var path := TEX_DIR + file_name
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


static func _make_base(
	albedo_file: String,
	normal_file: String,
	rough_file: String,
	tint: Color,
	roughness: float,
	metallic: float,
	normal_scale: float,
	triplanar: bool,
	world_triplanar: bool,
	uv_scale: Vector3
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	if not albedo_file.is_empty():
		mat.albedo_texture = _load_tex(albedo_file)
	if not normal_file.is_empty():
		mat.normal_enabled = true
		mat.normal_texture = _load_tex(normal_file)
		mat.normal_scale = normal_scale
	if not rough_file.is_empty():
		mat.roughness_texture = _load_tex(rough_file)
		mat.roughness = 1.0
	else:
		mat.roughness = roughness
	mat.metallic = metallic
	mat.uv1_scale = uv_scale
	mat.uv1_triplanar = triplanar
	mat.uv1_world_triplanar = world_triplanar
	return mat


static func _build_material(mat_name: String) -> StandardMaterial3D:
	match mat_name:
		# === Track 01: Sand Valley (World-space triplanar -> crisp & stretch-free) ===
		"M_SandRoad":
			return _make_base("sand_road_albedo.png", "sand_road_normal.png", "sand_road_roughness.png",
				Color(1, 1, 1), 0.78, 0.0, 1.15, true, true, Vector3(0.08, 0.08, 0.08))
		"M_DesertSand":
			return _make_base("desert_sand_albedo.png", "desert_sand_normal.png", "desert_sand_roughness.png",
				Color(1, 1, 1), 0.86, 0.0, 1.0, true, true, Vector3(0.045, 0.045, 0.045))
		"M_CanyonRock":
			return _make_base("canyon_rock_albedo.png", "canyon_rock_normal.png", "canyon_rock_roughness.png",
				Color(1, 1, 1), 0.84, 0.0, 1.35, true, true, Vector3(0.04, 0.04, 0.04))
		"M_CanyonDark":
			return _make_base("canyon_dark_albedo.png", "canyon_rock_normal.png", "canyon_rock_roughness.png",
				Color(1, 1, 1), 0.86, 0.0, 1.3, true, true, Vector3(0.05, 0.05, 0.05))
		"M_OasisGrass":
			var og := _make_base("oasis_grass_albedo.png", "oasis_grass_normal.png", "oasis_grass_roughness.png",
				Color(1, 1, 1), 0.72, 0.0, 0.85, true, true, Vector3(0.09, 0.09, 0.09))
			# Leaf glow (backlight SSS) lets warm sunlight shine through palm fronds & shrubs!
			og.backlight_enabled = true
			og.backlight = Color(0.55, 0.94, 0.24)
			return og
		"M_PalmTrunk":
			return _make_base("palm_trunk_albedo.png", "palm_trunk_normal.png", "palm_trunk_roughness.png",
				Color(1, 1, 1), 0.88, 0.0, 1.2, true, true, Vector3(0.22, 0.22, 0.22))
		"M_ShortcutRoad":
			var sc := _make_base("shortcut_road_albedo.png", "shortcut_road_normal.png", "",
				Color(1, 1, 1), 0.42, 0.1, 0.8, true, true, Vector3(0.11, 0.11, 0.11))
			sc.clearcoat_enabled = true
			sc.clearcoat = 0.25
			sc.emission_enabled = true
			sc.emission = Color(0.12, 0.55, 0.24)
			sc.emission_energy_multiplier = 0.28
			return sc
		"M_JumpRamp":
			var jr := _make_base("jump_ramp_albedo.png", "jump_ramp_normal.png", "",
				Color(1, 1, 1), 0.38, 0.08, 0.9, true, true, Vector3(0.08, 0.08, 0.08))
			jr.emission_enabled = true
			jr.emission = Color(1.0, 0.6, 0.08)
			jr.emission_energy_multiplier = 0.35
			return jr
		"M_RoadStripe":
			return _make_base("", "sand_road_normal.png", "",
				Color(0.98, 0.90, 0.70), 0.65, 0.0, 0.35, true, true, Vector3(0.2, 0.2, 0.2))
		"M_CurbRed":
			var cr := _make_base("", "metal_grain_normal.png", "",
				Color(0.92, 0.18, 0.15), 0.44, 0.05, 0.25, true, true, Vector3(0.2, 0.2, 0.2))
			cr.clearcoat_enabled = true
			cr.clearcoat = 0.35
			return cr
		"M_CurbWhite":
			var cw := _make_base("", "metal_grain_normal.png", "",
				Color(0.96, 0.96, 0.94), 0.42, 0.02, 0.22, true, true, Vector3(0.2, 0.2, 0.2))
			cw.clearcoat_enabled = true
			cw.clearcoat = 0.3
			return cw
		"M_CheckerDark":
			return _make_base("", "metal_grain_normal.png", "",
				Color(0.11, 0.12, 0.15), 0.48, 0.1, 0.25, true, true, Vector3(0.25, 0.25, 0.25))
		"M_OasisWater":
			var wm := _make_base("", "oasis_water_normal.png", "",
				Color(0.08, 0.74, 0.86, 0.92), 0.08, 0.12, 0.95, true, true, Vector3(0.055, 0.055, 0.055))
			wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			wm.clearcoat_enabled = true
			wm.clearcoat = 0.8
			wm.clearcoat_roughness = 0.06
			return wm
		"M_CrystalBlue":
			var cb := _make_base("", "canyon_rock_normal.png", "",
				Color(0.22, 0.86, 1.0), 0.12, 0.15, 0.5, true, true, Vector3(0.2, 0.2, 0.2))
			cb.emission_enabled = true
			cb.emission = Color(0.18, 0.82, 1.0)
			cb.emission_energy_multiplier = 2.4
			cb.clearcoat_enabled = true
			return cb
		"M_CrystalPurple":
			var cp := _make_base("", "canyon_rock_normal.png", "",
				Color(0.76, 0.28, 1.0), 0.12, 0.15, 0.5, true, true, Vector3(0.2, 0.2, 0.2))
			cp.emission_enabled = true
			cp.emission = Color(0.74, 0.22, 1.0)
			cp.emission_energy_multiplier = 2.4
			cp.clearcoat_enabled = true
			return cp
		"M_BoostPad":
			var bp := _make_base("", "jump_ramp_normal.png", "",
				Color(1.0, 0.82, 0.12), 0.2, 0.3, 0.7, true, true, Vector3(0.2, 0.2, 0.2))
			bp.emission_enabled = true
			bp.emission = Color(1.0, 0.78, 0.10)
			bp.emission_energy_multiplier = 2.2
			bp.clearcoat_enabled = true
			return bp

		# === Buggy 01 (Clearcoat glossy arcade paint + chunky rubber tread + metallic rims) ===
		"M_BuggyBody":
			var bb := _make_base("", "metal_grain_normal.png", "",
				Color(0.90, 0.16, 0.16), 0.16, 0.58, 0.14, true, false, Vector3(1.5, 1.5, 1.5))
			# Fresh car-wash clear coat paint -> catches real-time ReflectionProbe mirror shine!
			bb.clearcoat_enabled = true
			bb.clearcoat = 1.0
			bb.clearcoat_roughness = 0.05
			return bb
		"M_BuggyWhite":
			var bw := _make_base("", "metal_grain_normal.png", "",
				Color(0.96, 0.96, 0.98), 0.18, 0.32, 0.12, true, false, Vector3(1.5, 1.5, 1.5))
			bw.clearcoat_enabled = true
			bw.clearcoat = 1.0
			bw.clearcoat_roughness = 0.06
			return bw
		"M_BuggyChassis":
			return _make_base("", "metal_grain_normal.png", "",
				Color(0.16, 0.17, 0.22), 0.45, 0.65, 0.32, true, false, Vector3(2.0, 2.0, 2.0))
		"M_Rollcage":
			return _make_base("", "metal_grain_normal.png", "",
				Color(0.28, 0.30, 0.38), 0.30, 0.78, 0.25, true, false, Vector3(2.0, 2.0, 2.0))
		"M_RimGold":
			var rg := _make_base("", "metal_grain_normal.png", "",
				Color(0.98, 0.78, 0.18), 0.22, 0.90, 0.22, true, false, Vector3(2.0, 2.0, 2.0))
			rg.clearcoat_enabled = true
			return rg
		"M_TireRubber":
			return _make_base("", "tire_normal.png", "tire_roughness.png",
				Color(0.11, 0.11, 0.13), 0.88, 0.0, 1.35, true, false, Vector3(1.8, 1.8, 1.8))
		"M_SeatDark":
			return _make_base("", "fabric_normal.png", "",
				Color(0.19, 0.14, 0.26), 0.76, 0.0, 0.55, true, false, Vector3(2.6, 2.6, 2.6))
		"M_Headlight":
			var hl := _make_base("", "", "", Color(1.0, 0.96, 0.80), 0.08, 0.0, 0.0, false, false, Vector3.ONE)
			hl.emission_enabled = true
			hl.emission = Color(1.0, 0.95, 0.75)
			hl.emission_energy_multiplier = 3.2
			return hl
		"M_Taillight":
			var tl := _make_base("", "", "", Color(1.0, 0.32, 0.08), 0.1, 0.0, 0.0, false, false, Vector3.ONE)
			tl.emission_enabled = true
			tl.emission = Color(1.0, 0.42, 0.08)
			tl.emission_energy_multiplier = 3.5
			return tl

		# === Void Lord (Stylized fabric weave, soft skin, metallic gold, glowing cosmic trim) ===
		"M_VL_VestPurple":
			var vp := _make_base("", "fabric_normal.png", "",
				Color(0.36, 0.18, 0.62), 0.90, 0.0, 1.35, true, false, Vector3(4.2, 4.2, 4.2))
			# Matte fabric jacket revealing crisp woven cloth texture under side sunlight!
			vp.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
			vp.clearcoat_enabled = false
			vp.rim_enabled = true
			vp.rim = 0.18
			vp.rim_tint = 0.5
			return vp
		"M_VL_VestDark":
			return _make_base("", "fabric_normal.png", "",
				Color(0.16, 0.14, 0.25), 0.92, 0.0, 1.25, true, false, Vector3(4.5, 4.5, 4.5))
		"M_VL_Pants":
			return _make_base("", "fabric_normal.png", "",
				Color(0.19, 0.19, 0.28), 0.90, 0.0, 1.15, true, false, Vector3(4.0, 4.0, 4.0))
		"M_VL_Boot":
			var bt := _make_base("", "metal_grain_normal.png", "",
				Color(0.24, 0.19, 0.40), 0.42, 0.18, 0.35, true, false, Vector3(2.8, 2.8, 2.8))
			bt.clearcoat_enabled = true
			bt.clearcoat = 0.35
			return bt
		"M_VL_Gold":
			return _make_base("", "metal_grain_normal.png", "",
				Color(0.98, 0.78, 0.18), 0.22, 0.92, 0.22, true, false, Vector3(2.4, 2.4, 2.4))
		"M_VL_CyanTrim":
			var ct := _make_base("", "", "", Color(0.28, 0.90, 1.0), 0.16, 0.2, 0.0, false, false, Vector3.ONE)
			ct.emission_enabled = true
			ct.emission = Color(0.28, 0.90, 1.0)
			ct.emission_energy_multiplier = 2.4
			return ct
		"M_VL_Skin":
			var sk := _make_base("", "", "", Color(0.52, 0.30, 0.19), 0.56, 0.0, 0.0, false, false, Vector3.ONE)
			sk.rim_enabled = true
			sk.rim = 0.22
			sk.rim_tint = 0.5
			return sk
		"M_VL_Hair":
			return _make_base("", "fabric_normal.png", "", Color(0.09, 0.06, 0.05), 0.86, 0.0, 0.55, true, false, Vector3(4.5, 4.5, 4.5))
		"M_VL_Beard":
			return _make_base("", "fabric_normal.png", "", Color(0.14, 0.09, 0.07), 0.84, 0.0, 0.45, true, false, Vector3(4.5, 4.5, 4.5))
		"M_VL_EyeWhite":
			var ew := _make_base("", "", "", Color(0.98, 0.98, 0.99), 0.14, 0.0, 0.0, false, false, Vector3.ONE)
			ew.clearcoat_enabled = true
			return ew
		"M_VL_EyeDark":
			var ed := _make_base("", "", "", Color(0.07, 0.05, 0.04), 0.08, 0.0, 0.0, false, false, Vector3.ONE)
			ed.clearcoat_enabled = true
			ed.clearcoat = 1.0
			return ed
		"M_VL_Smile":
			var sm := _make_base("", "", "", Color(0.98, 0.97, 0.95), 0.20, 0.0, 0.0, false, false, Vector3.ONE)
			sm.clearcoat_enabled = true
			return sm

		# === Air Vehicles & Sky Archipelago ===
		"M_PlanePurple":
			var pp := _make_base("", "metal_grain_normal.png", "",
				Color(0.38, 0.19, 0.66), 0.14, 0.62, 0.12, true, false, Vector3(1.4, 1.4, 1.4))
			pp.clearcoat_enabled = true
			pp.clearcoat = 1.0
			pp.clearcoat_roughness = 0.05
			return pp
		"M_SkyGrass":
			var sg := _make_base("oasis_grass_albedo.png", "oasis_grass_normal.png", "oasis_grass_roughness.png",
				Color(1, 1, 1), 0.72, 0.0, 0.85, true, true, Vector3(0.06, 0.06, 0.06))
			sg.backlight_enabled = true
			sg.backlight = Color(0.55, 0.95, 0.28)
			return sg

		# === Sea Vehicles & Coral Harbor ===
		"M_BoatPurple":
			var bp := _make_base("", "metal_grain_normal.png", "",
				Color(0.38, 0.18, 0.66), 0.12, 0.60, 0.12, true, false, Vector3(1.5, 1.5, 1.5))
			bp.clearcoat_enabled = true
			bp.clearcoat = 1.0
			bp.clearcoat_roughness = 0.04
			return bp
		"M_BoatGold":
			var bg := _make_base("", "metal_grain_normal.png", "",
				Color(0.98, 0.78, 0.18), 0.18, 0.92, 0.18, true, false, Vector3(2.0, 2.0, 2.0))
			bg.clearcoat_enabled = true
			return bg
		"M_SeaGrass":
			var seag := _make_base("oasis_grass_albedo.png", "oasis_grass_normal.png", "oasis_grass_roughness.png",
				Color(1, 1, 1), 0.70, 0.0, 0.85, true, true, Vector3(0.06, 0.06, 0.06))
			seag.backlight_enabled = true
			seag.backlight = Color(0.52, 0.95, 0.26)
			return seag
		"M_SeaSand":
			return _make_base("desert_sand_albedo.png", "desert_sand_normal.png", "desert_sand_roughness.png",
				Color(1.0, 0.96, 0.88), 0.82, 0.0, 0.95, true, true, Vector3(0.05, 0.05, 0.05))

		_:
			return null
