extends Node3D
class_name DeveloperView

const WALK_COLOR := Color("#70f3a0")
const VEHICLE_COLOR := Color("#62b5ff")
const SOUND_COLOR := Color("#ffe486")

var _level: StructureBuilder
var _player: FirstPersonPlayer
var _vision: VisionFilter
var _sonar: SonarSystem
var _street: StreetPerception
var _level_id: int
var _goal: String
var _active := false
var _panel_enabled := true
var _routes_enabled := true
var _collision_enabled := false
var _sound_enabled := false
var _refresh_left := 0.0
var _original_environment: Environment
var _original_vision := true
var _original_sonar := true
var _original_layers: Dictionary = {}
var _copies: Array[VisualInstance3D] = []
var _collision_copies: Array[MeshInstance3D] = []
var _target_list: Array[Node] = []
var _light: DirectionalLight3D
var _neutral := Environment.new()
var _panel: PanelContainer
var _readout: Label
var _routes := ImmediateMesh.new()
var _sounds := ImmediateMesh.new()
var _line_material := StandardMaterial3D.new()
var _last_strike := -1

func setup(level_node: StructureBuilder, player: FirstPersonPlayer, vision: VisionFilter,
		sonar: SonarSystem, street: StreetPerception, level_id: int, goal: String) -> void:
	_level = level_node
	_player = player
	_vision = vision
	_sonar = sonar
	_street = street
	_level_id = level_id
	_goal = goal

func _ready() -> void:
	set_process(false)
	_neutral.background_mode = Environment.BG_COLOR
	_neutral.background_color = Color("#626a73")
	_neutral.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_neutral.ambient_light_color = Color("#e4e7eb")
	_neutral.ambient_light_energy = 0.65
	_light = DirectionalLight3D.new()
	_light.rotation_degrees = Vector3(-54, -34, 0)
	_light.light_energy = 0.82
	_light.hide()
	add_child(_light)
	_line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line_material.vertex_color_use_as_albedo = true
	_add_line_mesh(_routes)
	_add_line_mesh(_sounds)
	_build_panel()
	TlaEvents.strike_hit.connect(_record_strike)

func _unhandled_key_input(event: InputEvent) -> void:
	if not TlaDeveloper.unlocked or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_F1:
		_set_active(not _active)
	elif _active:
		match event.physical_keycode:
			KEY_F2:
				_collision_enabled = not _collision_enabled
				_draw_collisions()
			KEY_F3:
				_routes_enabled = not _routes_enabled
			KEY_F4:
				_sound_enabled = not _sound_enabled
			KEY_F5:
				_panel_enabled = not _panel_enabled
				_panel.visible = _panel_enabled
			_:
				return
		_refresh()
	else:
		return
	get_viewport().set_input_as_handled()

func _set_active(on: bool) -> void:
	_active = on
	if _level is NeighborhoodLevel:
		(_level as NeighborhoodLevel).set_developer_marks(on)
	if on:
		_original_environment = _player.head_camera.environment
		_original_vision = _vision.visible
		_original_sonar = _sonar.visible
		_player.head_camera.environment = _neutral
		_vision.hide()
		_sonar.hide()
		_light.show()
		_target_list = get_tree().get_nodes_in_group("reveal_targets")
		_build_debug_geometry()
		_draw_collisions()
		_refresh()
	else:
		_player.head_camera.environment = _original_environment
		_vision.visible = _original_vision
		_sonar.visible = _original_sonar
		_light.hide()
		_routes.clear_surfaces()
		_sounds.clear_surfaces()
		_clear_collision_copies()
		for visual in _original_layers:
			if is_instance_valid(visual):
				visual.layers = _original_layers[visual]
		_original_layers.clear()
		for copy in _copies:
			if is_instance_valid(copy):
				copy.hide()
				copy.queue_free()
		_copies.clear()
		_target_list.clear()
	_panel.visible = on and _panel_enabled
	set_process(on)

func _build_debug_geometry() -> void:
	var surface := StandardMaterial3D.new()
	surface.albedo_color = Color("#918b80")
	surface.roughness = 0.95
	var line := EdgeMeshFactory.line_material(Color("#22262b"))
	var detail := EdgeMeshFactory.line_material(Color("#f4deb0"))
	for node in _target_list:
		var target := node as RevealTarget
		if target == null or not _level.is_ancestor_of(target):
			continue
		var solid := target.solid_mesh
		# 行人、车辆和多数道具原本只有模型线框，极小的实心核用于显形。
		var has_surface := is_instance_valid(solid) and solid.scale.abs().length_squared() > 0.01
		if has_surface:
			_copy_mesh(solid, surface)
		if is_instance_valid(target.edge_mesh):
			_copy_mesh(target.edge_mesh, line if has_surface else detail)
		var sign := target.label_3d
		if is_instance_valid(sign):
			var copy := sign.duplicate(0) as Label3D
			copy.modulate = Color.WHITE
			sign.get_parent().add_child(copy)
			copy.show()
			_replace_layers(sign, copy)

func _copy_mesh(source: MeshInstance3D, material: Material) -> void:
	if source.mesh == null or _original_layers.has(source):
		return
	var copy := MeshInstance3D.new()
	copy.mesh = source.mesh
	copy.material_override = material
	copy.transform = source.transform
	copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	source.get_parent().add_child(copy)
	_replace_layers(source, copy)

func _replace_layers(source: VisualInstance3D, copy: VisualInstance3D) -> void:
	# 原材质仍由玩法更新。调试画面只绘制独立的副本。
	_original_layers[source] = source.layers
	copy.layers = source.layers
	source.layers = 0
	_copies.append(copy)

func _draw_collisions() -> void:
	_clear_collision_copies()
	if not _collision_enabled:
		return
	var outline := EdgeMeshFactory.line_material(Color("#ff8558"))
	for node in _level.find_children("*", "CollisionShape3D", true, false):
		var collider := node as CollisionShape3D
		if collider.disabled or collider.shape == null:
			continue
		var copy := MeshInstance3D.new()
		copy.mesh = collider.shape.get_debug_mesh()
		copy.material_override = outline
		collider.add_child(copy)
		_collision_copies.append(copy)

func _clear_collision_copies() -> void:
	for copy in _collision_copies:
		if is_instance_valid(copy):
			copy.hide()
			copy.queue_free()
	_collision_copies.clear()

func _process(delta: float) -> void:
	_refresh_left -= delta
	if _refresh_left <= 0.0:
		_refresh()

func _refresh() -> void:
	_refresh_left = 0.3
	var walkers := get_tree().get_nodes_in_group("crowd_walkers")
	var vehicles := get_tree().get_nodes_in_group("silent_vehicles")
	var walk_states := {
		CrowdWalker.State.WALK: 0, CrowdWalker.State.PAUSE: 0, CrowdWalker.State.ESCORT: 0,
		CrowdWalker.State.ESCORT_WAIT: 0, CrowdWalker.State.BLOCKED: 0,
	}
	var waiting_cars := 0
	_routes.clear_surfaces()
	if _routes_enabled and not (walkers.is_empty() and vehicles.is_empty()):
		_routes.surface_begin(Mesh.PRIMITIVE_LINES, _line_material)
		for node in walkers:
			var walker := node as CrowdWalker
			walk_states[walker.state()] += 1
			_route(walker.travel_from, walker.travel_to, walker.global_position, walker.travel_direction(), WALK_COLOR)
			_state_marker(walker.global_position, walker.state())
		for node in vehicles:
			var vehicle := node as SilentVehicle
			var direction := (vehicle.travel_to - vehicle.travel_from).normalized()
			if vehicle.is_waiting_at_crossing():
				direction = Vector3.ZERO
				waiting_cars += 1
			_route(vehicle.travel_from, vehicle.travel_to, vehicle.global_position, direction, VEHICLE_COLOR)
		_routes.surface_end()
	var playing: Array[AudioStreamPlayer3D] = []
	if _sound_enabled or _panel_enabled:
		for node in get_parent().find_children("*", "AudioStreamPlayer3D", true, false):
			var source := node as AudioStreamPlayer3D
			if source.playing:
				playing.append(source)
	_draw_sound_ranges(playing)
	if _panel_enabled:
		_update_panel(walkers.size(), vehicles.size(), playing.size(), walk_states, waiting_cars)

# 行人头顶的状态标记：陪同用白框、等人用橙框、被挡用红框。
# 路线只说明"他往哪走"，状态说明"他此刻在干什么"——两者缺一不可。
func _state_marker(at: Vector3, state: CrowdWalker.State) -> void:
	var color := WALK_COLOR
	var size := 0.16
	match state:
		CrowdWalker.State.PAUSE:
			color = Color("#ffe486")
		CrowdWalker.State.ESCORT:
			color = Color.WHITE
			size = 0.24
		CrowdWalker.State.ESCORT_WAIT:
			color = Color("#ffb347")
			size = 0.24
		CrowdWalker.State.BLOCKED:
			color = Color("#ff5a5a")
			size = 0.30
	var top := at + Vector3.UP * 2.05
	var ax := Vector3(size, 0.0, 0.0)
	var az := Vector3(0.0, 0.0, size)
	_segment(_routes, top - ax, top + ax, color)
	_segment(_routes, top - az, top + az, color)
	_segment(_routes, top + Vector3.UP * size, top + Vector3.UP * size + ax, color)
	_segment(_routes, top + Vector3.UP * size, top + Vector3.UP * size + az, color)

func _route(from: Vector3, to: Vector3, at: Vector3, direction: Vector3, color: Color) -> void:
	var lift := Vector3.UP * 0.18
	var start := from + lift
	var end := to + lift
	_segment(_routes, start, end, color)
	_segment(_routes, start, start + Vector3.UP * 0.38, color)
	_segment(_routes, end, end + Vector3.UP * 0.7, color)
	var arrow := at + Vector3.UP * 0.68
	var tip := arrow + direction * 1.2
	var side := direction.cross(Vector3.UP) * 0.25
	_segment(_routes, arrow, tip, color)
	_segment(_routes, tip, tip - direction * 0.4 + side, color)
	_segment(_routes, tip, tip - direction * 0.4 - side, color)

func _draw_sound_ranges(playing: Array[AudioStreamPlayer3D]) -> void:
	_sounds.clear_surfaces()
	if not _sound_enabled or playing.is_empty():
		return
	_sounds.surface_begin(Mesh.PRIMITIVE_LINES, _line_material)
	for source in playing:
		var center := source.global_position
		_segment(_sounds, center, center + Vector3.UP * 0.9, SOUND_COLOR)
		if source.max_distance > 0.0:
			const STEPS := 36
			for i in range(STEPS):
				var a := TAU * i / STEPS
				var b := TAU * (i + 1) / STEPS
				_segment(_sounds, center + Vector3(cos(a), 0.0, sin(a)) * source.max_distance,
					center + Vector3(cos(b), 0.0, sin(b)) * source.max_distance, SOUND_COLOR)
	_sounds.surface_end()

func _segment(mesh: ImmediateMesh, a: Vector3, b: Vector3, color: Color) -> void:
	mesh.surface_set_color(color)
	mesh.surface_add_vertex(to_local(a))
	mesh.surface_set_color(color)
	mesh.surface_add_vertex(to_local(b))

func _add_line_mesh(mesh: ImmediateMesh) -> void:
	var lines := MeshInstance3D.new()
	lines.mesh = mesh
	lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lines)

func _build_panel() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.07, 0.09, 0.91)
	style.set_content_margin_all(10)
	_panel.add_theme_stylebox_override("panel", style)
	layer.add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_panel.offset_left = -373.0
	_panel.offset_right = -12.0
	_panel.offset_top = 12.0
	_readout = Label.new()
	_readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_readout.add_theme_font_override("font", TlaFont.cjk())
	_readout.add_theme_font_size_override("font_size", 14)
	_panel.add_child(_readout)
	_panel.hide()

func _update_panel(walkers: int, vehicles: int, sounds: int, walk_states: Dictionary, waiting_cars: int) -> void:
	var fps := Engine.get_frames_per_second()
	var p := _player.global_position
	var space := AudioBus.current_space()
	var region_name := "本关无分区"
	if _level is NeighborhoodLevel:
		region_name = String((_level as NeighborhoodLevel).active_region().get("label", "社区"))
	var seed_text := "固定布局"
	if _level is Level25Builder:
		seed_text = str((_level as Level25Builder).layout_seed)
	var shown := 0
	for node in _target_list:
		if is_instance_valid(node) and (node as RevealTarget).is_revealing():
			shown += 1
	var condition := _player.condition
	var character := "体力、疲劳、紧张、熟练度：未接入"
	if condition != null:
		character = "体力 %.0f%%　疲劳 %.0f%%　紧张 %.0f%%　熟练度 %.0f%%" % [
			condition.stamina * 100, condition.fatigue * 100, condition.tension * 100, condition.skill * 100]
	var listening := "专注聆听：%s" % ("正在聆听" if _player.listening else "未按住")
	var perception := "环境噪声、注意力打断：未接入"
	if _street != null:
		perception = "环境噪声 %.0f%%　注意力%s" % [
			_street.noise * 100, "被打断" if _street.interruption > 0.0 else "正常"]
	var task_state := "阶段数据：未接入"
	if _level is LifeLevel:
		var life := _level as LifeLevel
		task_state = "已完成" if life.completed else life.information()
	var last_strike := "本关还未敲中"
	if _last_strike >= 0:
		last_strike = "上次敲中：%.1f 秒前" % ((Time.get_ticks_msec() - _last_strike) / 1000.0)
	# 交互目标：玩家按 E 到底会选中谁。选错目标是最难查的一类问题。
	var selection := "交互目标：本关没有交互点"
	if _level is LifeLevel:
		var info := (_level as LifeLevel).debug_selection()
		selection = "交互目标：附近没有可按 E 的东西"
		if not info.is_empty():
			selection = "交互目标 %s（%s，%.1fm / 可及 %.1fm）" % [
				info["hint"], info["name"], info["distance"], info["reach"]]
	var countdown := ""
	if _level is LifeLevel and (_level as LifeLevel).remaining > 0.0:
		countdown = "　预约剩余 %d 秒" % ceili((_level as LifeLevel).remaining)
	var finished := 0
	for id: int in TlaProgress.playable_levels():
		if TlaProgress.is_completed(id):
			finished += 1
	var npc_line := "行人 %d（行走 %d　停顿 %d　陪同 %d　等同伴 %d　被挡 %d）" % [
		walkers, walk_states[CrowdWalker.State.WALK], walk_states[CrowdWalker.State.PAUSE],
		walk_states[CrowdWalker.State.ESCORT], walk_states[CrowdWalker.State.ESCORT_WAIT],
		walk_states[CrowdWalker.State.BLOCKED]]
	_readout.text = "\n".join([
		"开发者视图  %s  ·  %s" % [TlaDeveloper.version_text(), TlaProgress.level_title(_level_id)],
		"难度：%s　种子：%s" % ["真实" if TlaProgress.realism else "普通", seed_text],
		"坐标 %.1f / %.1f / %.1f　声学预设 %s" % [p.x, p.y, p.z, str(space)],
		"帧率 %d　平均帧时 %.1f 毫秒" % [fps, 1000.0 / maxf(1, fps)],
		npc_line,
		"车辆 %d（停让 %d）　播放中的空间声源 %d　显形 %d" % [vehicles, waiting_cars, sounds, shown],
		selection + countdown,
		"已通关 %d / %d 关" % [finished, TlaProgress.playable_levels().size()],
		character, listening + "　" + last_strike, perception,
		"区域 %s　·　清单和掩蔽详情未展开" % region_name,
		"任务　" + _goal, task_state,
		"F1 返回　F2 碰撞 %s　F3 路线 %s" % [_switch_text(_collision_enabled), _switch_text(_routes_enabled)],
		"F4 声源 %s　F5 隐藏面板" % _switch_text(_sound_enabled),
	])

func _switch_text(on: bool) -> String:
	return "开" if on else "关"

func _record_strike(_point: Vector3, _normal: Vector3, _collider: Object, _heavy: bool) -> void:
	_last_strike = Time.get_ticks_msec()
