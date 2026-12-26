class_name BuggyFX
extends Node3D

## GPU Particles & Exhaust Effects for arcade drift & speed feedback:
## - Desert dust plume at speed
## - Thick billowing white TIRE SMOKE clouds during drifts!
## - 2-tier Drift sparks (Yellow -> Cyan -> Roaring Gold/Orange)
## - Nitro boost trail + animated Exhaust HEAT HAZE shimmer behind tailpipes!

var _dust: GPUParticles3D
var _tire_smoke: GPUParticles3D
var _sparks: GPUParticles3D
var _boost: GPUParticles3D
var _heat_haze: MeshInstance3D
var _spark_mat: StandardMaterial3D


func _ready() -> void:
	_dust = _make_particles("DustPlume", 44, 0.52, 0.48, Color(0.92, 0.72, 0.44, 0.72), Vector3(0.0, 1.2, 2.5), 2.2, Vector3(0.95, 0.35, 0.5), false)
	_dust.position = Vector3(0.0, 0.25, 1.35)
	add_child(_dust)

	# Billowing white-cream tire smoke clouds on every drift!
	_tire_smoke = _make_particles("TireSmoke", 64, 0.88, 0.92, Color(0.94, 0.94, 0.96, 0.46), Vector3(0.0, 1.5, 1.8), 1.6, Vector3(1.15, 0.22, 0.35), false)
	_tire_smoke.position = Vector3(0.0, 0.35, 1.28)
	add_child(_tire_smoke)

	_sparks = _make_particles("DriftSparks", 64, 0.38, 0.18, Color(1.0, 0.78, 0.25), Vector3(0.0, 2.1, 4.2), 3.6, Vector3(1.15, 0.18, 0.35), true)
	_sparks.position = Vector3(0.0, 0.28, 1.22)
	_spark_mat = _sparks.draw_pass_1.surface_get_material(0) as StandardMaterial3D
	add_child(_sparks)

	_boost = _make_particles("BoostTrail", 64, 0.36, 0.26, Color(0.26, 0.90, 1.0), Vector3(0.0, 0.25, 8.2), 2.0, Vector3(0.55, 0.15, 0.2), true)
	_boost.position = Vector3(0.0, 0.68, 2.0)
	add_child(_boost)

	# Exhaust Heat Haze refractive distortion quad
	var hh_shader := load("res://assets/shaders/heat_haze.gdshader") as Shader
	if hh_shader != null:
		_heat_haze = MeshInstance3D.new()
		_heat_haze.name = "ExhaustHeatHaze"
		var qm := QuadMesh.new()
		qm.size = Vector2(2.4, 1.35)
		_heat_haze.mesh = qm
		var hm := ShaderMaterial.new()
		hm.shader = hh_shader
		_heat_haze.material_override = hm
		_heat_haze.position = Vector3(0.0, 0.72, 2.85)
		_heat_haze.visible = false
		add_child(_heat_haze)


func update_fx(speed: float, grounded: bool, drifting: bool, drift_tier: int, boosting: bool) -> void:
	if _dust:
		_dust.emitting = grounded and speed > 8.0
	if _tire_smoke:
		_tire_smoke.emitting = drifting and grounded and speed > 9.0
	if _sparks:
		_sparks.emitting = drifting and grounded and speed > 10.0
		if _spark_mat:
			var col := Color(1.0, 0.85, 0.30)
			if drift_tier == 1:
				col = Color(0.22, 0.92, 1.0)
			elif drift_tier >= 2:
				col = Color(1.0, 0.42, 0.10)
			_spark_mat.albedo_color = col
			_spark_mat.emission = col
			_spark_mat.emission_energy_multiplier = 2.4 + float(drift_tier) * 1.1
	if _boost:
		_boost.emitting = boosting
	if _heat_haze:
		_heat_haze.visible = speed > 12.0 or boosting
		if _heat_haze.material_override is ShaderMaterial:
			(_heat_haze.material_override as ShaderMaterial).set_shader_parameter("distortion", 0.019 if boosting else 0.009)


func _make_particles(
	p_name: String,
	amount: int,
	lifetime: float,
	box_size: float,
	color: Color,
	dir: Vector3,
	spread_speed: float,
	emission_extents: Vector3,
	emissive: bool
) -> GPUParticles3D:
	var gp := GPUParticles3D.new()
	gp.name = p_name
	gp.amount = amount
	gp.lifetime = lifetime
	gp.local_coords = false
	gp.emitting = false

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = emission_extents
	pm.direction = dir.normalized()
	pm.spread = 36.0
	pm.initial_velocity_min = spread_speed * 0.6
	pm.initial_velocity_max = spread_speed * 1.4
	pm.gravity = Vector3(0.0, -3.5 if emissive else 1.8, 0.0)
	pm.scale_min = 0.65
	pm.scale_max = 1.45
	gp.process_material = pm

	var mesh: PrimitiveMesh = BoxMesh.new() if emissive else SphereMesh.new()
	if mesh is BoxMesh:
		(mesh as BoxMesh).size = Vector3.ONE * box_size
	else:
		(mesh as SphereMesh).radius = box_size * 0.5
		(mesh as SphereMesh).height = box_size
		(mesh as SphereMesh).radial_segments = 8
		(mesh as SphereMesh).rings = 6
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if color.a < 0.99 else BaseMaterial3D.TRANSPARENCY_DISABLED
	if emissive:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 2.8
	else:
		mat.roughness = 0.96
	mesh.material = mat
	gp.draw_pass_1 = mesh
	return gp
