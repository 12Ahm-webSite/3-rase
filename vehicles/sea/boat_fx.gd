class_name BoatFX
extends Node3D

## Hydro-Arcade FX for Jet Ski / Boat:
## - Long-lived curling FOAM WAKE tracing every single turn behind the boat
## - Wide side spray during Hydro-Drift
## - Dual SIDE SPLASH burst when landing back on the water after a jump!
## - Toned-down realistic plasma/fire rear jet nozzles

var _wake: GPUParticles3D
var _spray: GPUParticles3D
var _splash_l: GPUParticles3D
var _splash_r: GPUParticles3D
var _jet_l: MeshInstance3D
var _jet_r: MeshInstance3D


func _ready() -> void:
	# Persistent curving foam wake ribbon tracing every turn
	_wake = _make_particles("WaterWake", 110, 1.65, 0.85, Color(0.92, 0.96, 0.98, 0.68), Vector3(0.0, 0.35, 1.8), 1.4, Vector3(1.15, 0.10, 0.25), false)
	_wake.position = Vector3(0.0, 0.18, 2.2)
	add_child(_wake)

	_spray = _make_particles("DriftSpray", 72, 0.62, 0.44, Color(0.88, 0.96, 1.0, 0.76), Vector3(0.0, 2.6, 1.0), 4.0, Vector3(1.60, 0.18, 0.55), false)
	_spray.position = Vector3(0.0, 0.28, 0.55)
	add_child(_spray)

	# Dual side splash bursts fired immediately on landing after a jump!
	_splash_l = _make_particles("Splash_L", 38, 0.68, 0.52, Color(0.94, 0.98, 1.0, 0.86), Vector3(-1.8, 2.4, 0.2), 7.8, Vector3(0.35, 0.18, 0.95), true)
	_splash_l.position = Vector3(-1.35, 0.25, 0.2)
	add_child(_splash_l)

	_splash_r = _make_particles("Splash_R", 38, 0.68, 0.52, Color(0.94, 0.98, 1.0, 0.86), Vector3(1.8, 2.4, 0.2), 7.8, Vector3(0.35, 0.18, 0.95), true)
	_splash_r.position = Vector3(1.35, 0.25, 0.2)
	add_child(_splash_r)

	var cone := CylinderMesh.new()
	cone.top_radius = 0.03
	cone.bottom_radius = 0.24
	cone.height = 1.5
	cone.radial_segments = 12
	cone.rings = 5

	var fire_shader := load("res://assets/shaders/realistic_fire.gdshader") as Shader
	var mat: Material
	if fire_shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = fire_shader
		sm.set_shader_parameter("speed", 8.0)
		sm.set_shader_parameter("intensity", 2.0)  # Toned down so foam detail remains crystal clear!
		sm.set_shader_parameter("blue_plasma", true)
		mat = sm
	for i in range(2):
		var sx := -0.68 if i == 0 else 0.68
		var fl := MeshInstance3D.new()
		fl.name = "JetFlame_%s" % ("L" if i == 0 else "R")
		fl.mesh = cone
		fl.material_override = mat
		fl.position = Vector3(sx, 0.52, 2.85)
		fl.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		add_child(fl)
		if i == 0:
			_jet_l = fl
		else:
			_jet_r = fl


func trigger_landing_splash() -> void:
	for sp in [_splash_l, _splash_r]:
		if sp:
			sp.restart()
			sp.emitting = true


func update_fx(speed: float, on_water: bool, drifting: bool, boosting: bool) -> void:
	if _wake:
		_wake.emitting = on_water and speed > 5.0
	if _spray:
		_spray.emitting = on_water and drifting and speed > 9.0
	var flame_len := (1.45 if boosting else lerpf(0.50, 0.98, clampf(speed / 44.0, 0.0, 1.0))) * (0.9 + 0.16 * sin(Time.get_ticks_msec() * 0.05))
	for fl in [_jet_l, _jet_r]:
		if fl:
			fl.visible = speed > 2.5 or boosting
			fl.scale = Vector3(1.0, flame_len, 1.0)
			if fl.material_override is ShaderMaterial:
				(fl.material_override as ShaderMaterial).set_shader_parameter("blue_plasma", not boosting)


func _make_particles(p_name: String, amount: int, lifetime: float, size: float, color: Color, dir: Vector3, spd: float, ext: Vector3, one_shot: bool) -> GPUParticles3D:
	var gp := GPUParticles3D.new()
	gp.name = p_name
	gp.amount = amount
	gp.lifetime = lifetime
	gp.local_coords = false
	gp.one_shot = one_shot
	gp.explosiveness = 0.85 if one_shot else 0.0
	gp.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = ext
	pm.direction = dir.normalized()
	pm.spread = 34.0 if one_shot else 30.0
	pm.initial_velocity_min = spd * 0.65
	pm.initial_velocity_max = spd * 1.35
	pm.gravity = Vector3(0.0, -9.5 if one_shot else -1.8, 0.0)
	gp.process_material = pm
	var mesh := SphereMesh.new()
	mesh.radius = size * 0.5
	mesh.height = size
	mesh.radial_segments = 8
	mesh.rings = 6
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.88
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED  # Keeps foam crisp without blown-out glare!
	mesh.material = mat
	gp.draw_pass_1 = mesh
	return gp
