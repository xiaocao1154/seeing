extends CanvasLayer
class_name PauseMenu

const UI := preload("res://scripts/ui/pixel_ui.gd")

# 控制层在暂停时仍需响应，关卡和倒计时保持暂停。
var _panel: Panel
var _scroll: ScrollContainer
var _back: Button
var _title: Label
var _root: Control
var _list: VBoxContainer
var _settings: VBoxContainer
var level_id := 1
var _guide: VBoxContainer
var _exit_button: Button
var _from_play := false
var _camera_motion_button: Button
var _is_open: bool = false
var _transition_locked: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	_build()
	visible = false
	set_process_unhandled_input(true)

func is_open() -> bool:
	return _is_open

func _notification(what: int) -> void:
	# 切出窗口或把应用放到后台时，等玩家自己继续，而不是回来就开跑。
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED] and is_node_ready():
		open(true)

func _input(event: InputEvent) -> void:
	if not _is_open or not _guide.visible or not event is InputEventKey or not event.pressed:
		return
	var step := roundi(_scroll.size.y * 0.8) if event.keycode in [KEY_PAGEUP, KEY_PAGEDOWN] else 48
	if event.keycode in [KEY_UP, KEY_DOWN, KEY_PAGEUP, KEY_PAGEDOWN]:
		_scroll.scroll_vertical += step if event.keycode in [KEY_DOWN, KEY_PAGEDOWN] else -step
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not _transition_locked and event.is_action_pressed("field_guide"):
		if _is_open and _guide.visible:
			_back_from_page()
		elif _is_open:
			_show_guide()
		elif open():
			_show_guide(true)
		else:
			return
		get_viewport().set_input_as_handled()
		return
	if not event.is_action_pressed("ui_cancel") or _transition_locked:
		return
	if _is_open and _scroll.visible:
		_back_from_page()
	elif _is_open:
		close()
	elif not open():
		return
	get_viewport().set_input_as_handled()

func open(from_background: bool = false) -> bool:
	# 记录本等界面已暂停时，不接管它的暂停状态。
	if _is_open or _transition_locked or get_tree().paused:
		return false
	var life := get_tree().get_first_node_in_group("life_levels") as LifeLevel
	if life == null and get_tree().get_nodes_in_group("level_exits").is_empty():
		return false
	if life != null and life.completed:
		return false
	_is_open = true
	visible = true
	_show_list()
	if not from_background:
		UI.sound(self, "open")
	if from_background:
		_title.text = "离开窗口，已暂停"
		_panel.queue_redraw()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	return true

func lock_for_transition() -> void:
	_transition_locked = true
	close()

func close() -> void:
	if not _is_open:
		return
	_is_open = false
	if not _transition_locked:
		UI.sound(self, "close")
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if TlaInput.touch_enabled() else Input.MOUSE_MODE_CAPTURED

func _build() -> void:
	_root = Control.new()
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(UI.NIGHT, 0.84)
	_root.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = Panel.new()
	_panel.add_theme_stylebox_override("panel", UI.box(UI.NIGHT, UI.LINE))
	_root.add_child(_panel)
	_panel.draw.connect(func() -> void:
		if _title.text == "暂停" or _scroll.visible:
			UI.skyline(_panel, 134 if _scroll.visible else 25))
	_title = Label.new()
	_title.add_theme_font_override("font", UI.font())
	_title.add_theme_font_size_override("font_size", 24)
	_title.add_theme_color_override("font_color", UI.LAMP)
	_title.position = Vector2(25, 20)
	_panel.add_child(_title)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 9)
	_panel.add_child(_list)
	_add_button(_list, "继续游戏", close)
	_add_button(_list, "游戏设置", _show_settings)
	_add_button(_list, "本关操作" if TlaInput.touch_enabled() else "本关操作    I", _show_guide)
	if get_tree().get_first_node_in_group("life_levels") is NeighborhoodLevel:
		_add_button(_list, "重新开始社区任务", _restart_neighborhood)
	_exit_button = _add_button(_list, "返回主菜单", _go_menu)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_panel.add_child(_scroll)
	_settings = VBoxContainer.new()
	_settings.add_theme_constant_override("separation", 8)
	_settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_settings)
	_guide = VBoxContainer.new()
	_guide.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_guide.add_theme_constant_override("separation", 14)
	_scroll.add_child(_guide)
	_guide.hide()
	_back = _add_button(_panel, "返回", _back_from_page)
	_camera_motion_button = _add_button(_settings, "", _cycle_camera_motion)
	var text := _add_button(_settings, "加大提示文字    " + ("开" if TlaProgress.larger_text else "关"), TlaProgress.toggle_larger_text)
	TlaProgress.comfort_changed.connect(func() -> void:
		text.text = "加大提示文字    " + ("开" if TlaProgress.larger_text else "关"))
	preload("res://scripts/ui/comfort_settings.gd").fill(_settings, false)
	var realism := _add_button(_settings, "真实模式    " + ("开" if TlaProgress.realism else "关"), Callable())
	realism.pressed.connect(func() -> void:
		TlaProgress.set_realism(not TlaProgress.realism)
		TlaInjury.set_realism(TlaProgress.realism)
		realism.text = "真实模式    " + ("开" if TlaProgress.realism else "关"))
	get_viewport().size_changed.connect(_layout)
	_layout()

func _layout() -> void:
	var vp := Vector2(get_viewport().size)
	var zoom := clampf(minf(vp.y / 390.0, vp.x / 520.0), 0.58, clampf(vp.y / 720.0, 1.0, 1.8))
	_panel.scale = Vector2.ONE * zoom
	# 只露出完整的设置行，手机上用滚动条查看余下项目。
	var available := vp.y / zoom - 24
	var rows := clampi(floori((available - 88) / 50), 1, _settings.get_child_count())
	var compact := available < 400
	(_list.get_child(2) as Button).text = "本关操作" if TlaInput.touch_enabled() else "本关操作    I"
	_list.add_theme_constant_override("separation", 5 if compact else 9)
	var height := 88 + 50 * rows if _scroll.visible else 99 + _list.get_child_count() * (53 if compact else 57)
	var width := 496
	if _guide.visible:
		height = 552
		width = 760
	_panel.size = Vector2(minf(width, vp.x / zoom - 28), minf(height, available))
	_panel.position = (vp - _panel.size * zoom) * 0.5
	_list.position = Vector2(24, 80)
	_list.size = _panel.size - Vector2(48, 96)
	_scroll.position = _list.position
	_scroll.size = _list.size
	_back.size = Vector2(92, 42)
	_back.position = Vector2(_panel.size.x - 116, 12)

func _restart_neighborhood() -> void:
	close()
	if TlaProgress.resume_level in TlaProgress.COMMUNITY_LEVELS:
		TlaProgress.select(TlaProgress.resume_level)
	get_tree().reload_current_scene()

func _add_button(parent: Control, text: String, cb: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size.y = 48 if parent == _list else 42
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	UI.button(btn, parent == _panel)
	btn.focus_entered.connect(func() -> void:
		if _is_open and get_tree().paused:
			UI.sound(self, "move"))
	if parent == _settings:
		btn.pressed.connect(func() -> void: UI.sound(self, "open"))
	if cb.is_valid():
		btn.pressed.connect(cb)
	parent.add_child(btn)
	return btn

func _cycle_camera_motion() -> void:
	TlaProgress.set_camera_motion((TlaProgress.camera_motion + 1) % TlaProgress.CAMERA_MOTION_LABELS.size())
	_camera_motion_button.text = "镜头动效    " + TlaProgress.camera_motion_label()

func _show_list() -> void:
	_guide.hide()
	_from_play = false
	_title.text = "暂停"
	_list.show()
	UI.light_windows(_panel)
	UI.appear(_list)
	_scroll.hide()
	_back.hide()
	_layout()
	(_list.get_child(0) as Button).grab_focus()

func _show_settings() -> void:
	_guide.hide()
	_settings.show()
	_title.text = "游戏设置"
	_list.hide()
	_scroll.show()
	UI.light_windows(_panel)
	UI.appear(_scroll)
	_back.show()
	_layout()
	_camera_motion_button.text = "镜头动效    " + TlaProgress.camera_motion_label()
	_camera_motion_button.grab_focus()
	_scroll.scroll_vertical = 0
	UI.sound(self, "open")

func focus_exit() -> void:
	_exit_button.grab_focus()

func _back_from_page() -> void:
	if _from_play:
		close()
		return
	var was_guide := _guide.visible
	_show_list()
	(_list.get_child(2 if was_guide else 1) as Button).grab_focus()
	UI.sound(self, "close")

func _show_guide(direct := false) -> void:
	_from_play = direct
	_title.text = "本关操作"
	_settings.hide()
	_list.hide()
	for old in _guide.get_children():
		_guide.remove_child(old)
		old.queue_free()
	for entry in preload("res://scripts/ui/field_guide.gd").rows(level_id, TlaInput.touch_enabled()):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		_guide.add_child(row)
		for column in 2:
			var line := Label.new()
			line.add_theme_font_override("font", UI.font())
			line.add_theme_font_size_override("font_size", 28 if TlaProgress.larger_text else 24)
			line.add_theme_color_override("font_color", UI.LAMP if column == 0 else UI.PAPER)
			line.text = entry[column]
			if column == 0:
				line.custom_minimum_size.x = 156
			else:
				line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(line)
	_guide.show()
	_scroll.show()
	_back.show()
	_layout()
	_back.grab_focus()
	_scroll.scroll_vertical = 0
	UI.light_windows(_panel)
	UI.appear(_scroll)
	if not direct:
		UI.sound(self, "open")

func _go_menu() -> void:
	# 先解暂停再换场景：留着 paused=true 换过去，主菜单会整个静止。
	get_tree().paused = false
	_is_open = false
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
