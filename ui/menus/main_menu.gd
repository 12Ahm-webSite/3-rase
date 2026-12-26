extends Node3D

## 3rase Main Menu & Garage — Live 3D showcase turntable featuring Buggy, Boat, Plane & Driver,
## plus Glass-styled Mode Picker (Mixed / Land / Sea / Air) and Garage customization!

var _turntable: Node3D
var _garage_panel: PanelContainer
var _menu_panel: PanelContainer
var _loading_label: Label
var _loading_path: String = ""
var _char_label: Label
var _land_label: Label
var _sea_label: Label
var _air_label: Label
var _buggy_node: Node3D
var _boat_node: Node3D
var _plane_node: Node3D
var _driver_node: Node3D
var _shown_char_path: String = ""
var _shown_land_path: String = ""
var _shown_sea_path: String = ""
var _shown_air_path: String = ""


func _ready() -> void:
	PlayerConfig.ensure_loaded()
	_setup_showcase_3d()
	_build_ui()
	_refresh_garage_preview()


func _process(delta: float) -> void:
	if _turntable:
		_turntable.rotation.y += delta * 0.35
	if not _loading_path.is_empty():
		var progress := []
		var st := ResourceLoader.load_threaded_get_status(_loading_path, progress)
		if _loading_label and not progress.is_empty():
			_loading_label.text = "LOADING...  %d%%" % int(progress[0] * 100.0)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			var packed := ResourceLoader.load_threaded_get(_loading_path) as PackedScene
			_loading_path = ""
			if packed != null:
				get_tree().change_scene_to_packed(packed)
		elif st == ResourceLoader.THREAD_LOAD_FAILED:
			_loading_path = ""
			if _loading_label:
				_loading_label.text = "LOAD FAILED!"


func _setup_showcase_3d() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var cs := load("res://assets/shaders/raymarch_clouds_sky.gdshader") as Shader
	if cs:
		var sm := ShaderMaterial.new()
		sm.shader = cs
		sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.ssao_enabled = true
	env.ssao_radius = 1.6
	env.ssao_intensity = 2.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.07
	env.adjustment_saturation = 1.12
	env.glow_enabled = true
	env.glow_intensity = 0.28
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-36.0, -48.0, 0.0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	sun.shadow_blur = 2.6
	add_child(sun)

	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 4.2, 11.5)
	cam.current = true
	add_child(cam)
	cam.look_at(Vector3(0.0, 1.2, 0.0), Vector3.UP)

	_turntable = Node3D.new()
	_turntable.name = "GarageTurntable"
	add_child(_turntable)

	# Stylized circular pedestal
	var ped := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 6.2
	cm.bottom_radius = 6.8
	cm.height = 0.7
	ped.mesh = cm
	ped.position = Vector3(0.0, -0.35, 0.0)
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.14, 0.16, 0.28)
	pm.roughness = 0.25
	pm.metallic = 0.45
	ped.material_override = pm
	_turntable.add_child(ped)

	# Showcase nodes are swapped dynamically in _refresh_garage_preview()
	_refresh_turntable_models()


func _build_ui() -> void:
	var cl := CanvasLayer.new()
	add_child(cl)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	cl.add_child(root)

	# Title banner
	var title := _make_label("3RASE", 72, Color(1.0, 0.88, 0.24))
	title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	title.offset_left = -260; title.offset_right = 260
	title.offset_top = 28; title.offset_bottom = 112
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(title)

	var sub := _make_label("LAND  •  SEA  •  AIR  ARCADE RACING", 20, Color(0.45, 0.94, 1.0))
	sub.set_anchors_preset(Control.PRESET_CENTER_TOP)
	sub.offset_left = -300; sub.offset_right = 300
	sub.offset_top = 104; sub.offset_bottom = 136
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(sub)

	# Left Glass Menu: Mode Buttons
	_menu_panel = _make_card()
	_menu_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_menu_panel.offset_left = 36; _menu_panel.offset_right = 380
	_menu_panel.offset_top = -360; _menu_panel.offset_bottom = -36
	root.add_child(_menu_panel)
	var mbox := VBoxContainer.new()
	mbox.add_theme_constant_override("separation", 10)
	_menu_panel.add_child(mbox)

	mbox.add_child(_make_mode_btn("MIXED RACE  (TRIPLE HORIZON)", "res://scenes/mixed_race_prototype.tscn", Color(0.76, 0.34, 1.0)))
	mbox.add_child(_make_mode_btn("LAND RACE  (SAND VALLEY)", "res://scenes/race_prototype.tscn", Color(0.96, 0.62, 0.18)))
	mbox.add_child(_make_mode_btn("SEA RACE  (CORAL HARBOR)", "res://scenes/sea_race_prototype.tscn", Color(0.18, 0.84, 0.98)))
	mbox.add_child(_make_mode_btn("AIR RACE  (SKY ARCHIPELAGO)", "res://scenes/air_race_prototype.tscn", Color(0.32, 0.88, 0.44)))

	var garage_btn := Button.new()
	garage_btn.text = "GARAGE  (CHARACTER & VEHICLES)"
	garage_btn.custom_minimum_size = Vector2(300, 48)
	garage_btn.pressed.connect(func():
		_garage_panel.visible = not _garage_panel.visible
	)
	mbox.add_child(garage_btn)

	# Right Glass Panel: Garage Customization (independent Land/Sea/Air + 5 Characters!)
	_garage_panel = _make_card()
	_garage_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_garage_panel.offset_left = -400; _garage_panel.offset_right = -36
	_garage_panel.offset_top = -360; _garage_panel.offset_bottom = -36
	_garage_panel.visible = true
	root.add_child(_garage_panel)

	# Centered async loading indicator (prevents UI freeze when launching races!)
	_loading_label = _make_label("", 36, Color(1.0, 0.90, 0.28))
	_loading_label.set_anchors_preset(Control.PRESET_CENTER)
	_loading_label.offset_left = -220; _loading_label.offset_right = 220
	_loading_label.offset_top = -30; _loading_label.offset_bottom = 30
	_loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_label.visible = false
	root.add_child(_loading_label)
	var gbox := VBoxContainer.new()
	gbox.add_theme_constant_override("separation", 10)
	_garage_panel.add_child(gbox)

	var gtitle := _make_label("GARAGE  •  LOADOUT", 24, Color(1.0, 0.86, 0.25))
	gtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gbox.add_child(gtitle)

	_char_label = _add_selector_row(gbox, "DRIVER", func(dir: int):
		PlayerConfig.selected_char = (PlayerConfig.selected_char + dir + PlayerConfig.CHARACTERS.size()) % PlayerConfig.CHARACTERS.size()
		PlayerConfig.save_config()
		_refresh_garage_preview()
	)
	_land_label = _add_selector_row(gbox, "LAND", func(dir: int):
		PlayerConfig.selected_land = (PlayerConfig.selected_land + dir + PlayerConfig.LAND_VEHICLES.size()) % PlayerConfig.LAND_VEHICLES.size()
		PlayerConfig.save_config()
		_refresh_garage_preview()
	)
	_sea_label = _add_selector_row(gbox, "SEA", func(dir: int):
		PlayerConfig.selected_sea = (PlayerConfig.selected_sea + dir + PlayerConfig.SEA_VEHICLES.size()) % PlayerConfig.SEA_VEHICLES.size()
		PlayerConfig.save_config()
		_refresh_garage_preview()
	)
	_air_label = _add_selector_row(gbox, "AIR", func(dir: int):
		PlayerConfig.selected_air = (PlayerConfig.selected_air + dir + PlayerConfig.AIR_VEHICLES.size()) % PlayerConfig.AIR_VEHICLES.size()
		PlayerConfig.save_config()
		_refresh_garage_preview()
	)


func _add_selector_row(parent: VBoxContainer, tag: String, on_step: Callable) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var tag_lbl := _make_label(tag, 15, Color(0.55, 0.90, 1.0))
	tag_lbl.custom_minimum_size = Vector2(68, 0)
	row.add_child(tag_lbl)

	var prev_btn := Button.new()
	prev_btn.text = "<"
	prev_btn.custom_minimum_size = Vector2(40, 38)
	prev_btn.pressed.connect(func(): on_step.call(-1))
	row.add_child(prev_btn)

	var val_lbl := _make_label("-", 16, Color(1, 1, 1))
	val_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(val_lbl)

	var next_btn := Button.new()
	next_btn.text = ">"
	next_btn.custom_minimum_size = Vector2(40, 38)
	next_btn.pressed.connect(func(): on_step.call(1))
	row.add_child(next_btn)
	return val_lbl


func _refresh_turntable_models() -> void:
	if _turntable == null:
		return
	var ch := PlayerConfig.get_character()
	var lv := PlayerConfig.get_land_vehicle()
	var sv := PlayerConfig.get_sea_vehicle()
	var av := PlayerConfig.get_air_vehicle()

	if _shown_char_path != ch["model_path"]:
		_shown_char_path = ch["model_path"]
		if _driver_node: _driver_node.queue_free()
		var d_res := load(_shown_char_path) as PackedScene
		if d_res:
			_driver_node = d_res.instantiate()
			_driver_node.position = Vector3(0.0, 0.0, 2.55)
			_driver_node.scale = Vector3(1.15, 1.15, 1.15)
			_turntable.add_child(_driver_node)
			PBRMaterialLibrary.apply_to_node(_driver_node)

	if _shown_land_path != lv["model_path"]:
		_shown_land_path = lv["model_path"]
		if _buggy_node: _buggy_node.queue_free()
		var b_res := load(_shown_land_path) as PackedScene
		if b_res:
			_buggy_node = b_res.instantiate()
			_buggy_node.position = Vector3(-3.3, 0.0, 0.4)
			_buggy_node.rotation_degrees = Vector3(0.0, 22.0, 0.0)
			_turntable.add_child(_buggy_node)
			PBRMaterialLibrary.apply_to_node(_buggy_node)

	if _shown_sea_path != sv["model_path"]:
		_shown_sea_path = sv["model_path"]
		if _boat_node: _boat_node.queue_free()
		var s_res := load(_shown_sea_path) as PackedScene
		if s_res:
			_boat_node = s_res.instantiate()
			_boat_node.position = Vector3(0.0, 0.0, -1.6)
			_boat_node.scale = Vector3(0.85, 0.85, 0.85)
			_turntable.add_child(_boat_node)
			PBRMaterialLibrary.apply_to_node(_boat_node)

	if _shown_air_path != av["model_path"]:
		_shown_air_path = av["model_path"]
		if _plane_node: _plane_node.queue_free()
		var p_res := load(_shown_air_path) as PackedScene
		if p_res:
			_plane_node = p_res.instantiate()
			_plane_node.position = Vector3(3.3, 1.5, 0.4)
			_plane_node.rotation_degrees = Vector3(-8.0, -24.0, -14.0)
			_plane_node.scale = Vector3(0.75, 0.75, 0.75)
			_turntable.add_child(_plane_node)
			PBRMaterialLibrary.apply_to_node(_plane_node)


func _refresh_garage_preview() -> void:
	if _char_label:
		_char_label.text = PlayerConfig.get_character()["name"]
	if _land_label:
		_land_label.text = PlayerConfig.get_land_vehicle()["name"]
	if _sea_label:
		_sea_label.text = PlayerConfig.get_sea_vehicle()["name"]
	if _air_label:
		_air_label.text = PlayerConfig.get_air_vehicle()["name"]
	_refresh_turntable_models()


func _tint_mesh(root_node: Node, mat_name: String, col: Color) -> void:
	if root_node == null:
		return
	var stack := [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mi := n as MeshInstance3D
			for i in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(i)
				if mat != null and mat.resource_name == mat_name:
					var dup := mat.duplicate() as StandardMaterial3D
					if dup:
						dup.albedo_color = col
						mi.set_surface_override_material(i, dup)
		for c in n.get_children():
			stack.append(c)


func _make_mode_btn(text: String, scene_path: String, accent: Color) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(300, 50)
	btn.add_theme_color_override("font_color", accent)
	btn.pressed.connect(func():
		if not _loading_path.is_empty():
			return
		PlayerConfig.save_config()
		RacerInput.reset_touch()
		_loading_path = scene_path
		if _loading_label:
			_loading_label.text = "LOADING...  0%"
			_loading_label.visible = true
		if _menu_panel:
			_menu_panel.modulate.a = 0.55
		ResourceLoader.load_threaded_request(scene_path)
	)
	return btn


static func _make_card() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.16, 0.78)
	sb.border_color = Color(0.58, 0.88, 1.0, 0.38)
	sb.border_width_left = 2; sb.border_width_top = 2; sb.border_width_right = 2; sb.border_width_bottom = 2
	sb.corner_radius_top_left = 14; sb.corner_radius_top_right = 14; sb.corner_radius_bottom_left = 14; sb.corner_radius_bottom_right = 14
	sb.content_margin_left = 18; sb.content_margin_right = 18; sb.content_margin_top = 14; sb.content_margin_bottom = 14
	p.add_theme_stylebox_override("panel", sb)
	return p


static func _make_label(txt: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.08, 0.95))
	l.add_theme_constant_override("outline_size", 4)
	return l
