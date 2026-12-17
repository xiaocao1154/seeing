extends CanvasLayer
class_name PauseMenu

# 控制层在暂停时仍需响应，关卡和倒计时保持暂停。
var _panel: Panel
var _scroll: ScrollContainer
var _back: Button
var _title: Label
var _root: Control
var _list: VBoxContainer
var _settings: VBoxContainer
var _camera_motion_button: Button
var _is_open: bool = false
var _transition_locked: bool = false
var _font: Font

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	_font = TlaFont.cjk()
	_build()
	visible = false
	set_process_unhandled_input(true)

func is_open() -> bool:
	return _is_open

func _notification(what: int) -> void:
	# 切出窗口或把应用放到后台时，等玩家自己继续，而不是回来就开跑。
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED] and is_node_ready():
		open(true)

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel") or _transition_locked:
		return
	if _is_open and _scroll.visible:
		_show_list()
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
	if from_background:
		_title.text = "离开窗口，已暂停"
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
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if TlaInput.touch_enabled() else Input.MOUSE_MODE_CAPTURED

func _build() -> void:
	_root = Control.new()
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.77)
	_root.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = Panel.new()
	_panel.add_theme_stylebox_override("panel", _box(Color("#151515"), Color("#575654"), 16))
	_root.add_child(_panel)
	_title = Label.new()
	_title.add_theme_font_override("font", _font)
	_title.add_theme_font_size_override("font_size", 23)
	_title.position = Vector2(25, 16)
	_panel.add_child(_title)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 9)
	_panel.add_child(_list)
	_add_button(_list, "继续游戏", close)
	_add_button(_list, "游戏设置", _show_settings)
	if get_tree().get_first_node_in_group("life_levels") is NeighborhoodLevel:
		_add_button(_list, "重新开始社区任务", _restart_neighborhood)
	_add_button(_list, "返回主菜单", _go_menu)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_panel.add_child(_scroll)
	_settings = VBoxContainer.new()
	_settings.add_theme_constant_override("separation", 8)
	_settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_settings)
	_back = _add_button(_panel, "返回", _show_list)
	_back.position = Vector2.ZERO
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
	var zoom := clampf(minf(vp.x / 760.0, vp.y / 390.0), 0.75, 1.8) if TlaInput.touch_enabled() else clampf(vp.y / 820.0, 0.85, 1.7)
	_panel.scale = Vector2.ONE * zoom
	_panel.size = Vector2(minf(478, vp.x / zoom - 28), minf(370, vp.y / zoom - 24))
	_panel.position = (vp - _panel.size * zoom) * 0.5
	_list.position = Vector2(24, 68)
	_list.size = _panel.size - Vector2(48, 88)
	_scroll.position = _list.position
	_scroll.size = _list.size
	_back.size = Vector2(92, 42)
	_back.position = Vector2(_panel.size.x - 116, 12)

func _box(bg: Color, border: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	box.content_margin_left = 18
	return box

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
	btn.add_theme_font_override("font", _font)
	btn.add_theme_font_size_override("font_size", 18)
	btn.add_theme_color_override("font_color", Color("#e7e5e1"))
	btn.add_theme_stylebox_override("normal", _box(Color("#101010"), Color("#62615e"), 21))
	for state in ["hover", "pressed", "focus"]:
		btn.add_theme_stylebox_override(state, _box(Color("#f0eeea"), Color.WHITE, 21))
		btn.add_theme_color_override("font_" + state + "_color", Color("#111111"))
	if cb.is_valid():
		btn.pressed.connect(cb)
	parent.add_child(btn)
	return btn

func _cycle_camera_motion() -> void:
	TlaProgress.set_camera_motion((TlaProgress.camera_motion + 1) % TlaProgress.CAMERA_MOTION_LABELS.size())
	_camera_motion_button.text = "镜头动效    " + TlaProgress.camera_motion_label()

func _show_list() -> void:
	_title.text = "暂停"
	_list.show()
	_scroll.hide()
	_back.hide()
	(_list.get_child(0) as Button).grab_focus()

func _show_settings() -> void:
	_title.text = "游戏设置"
	_list.hide()
	_scroll.show()
	_back.show()
	_camera_motion_button.text = "镜头动效    " + TlaProgress.camera_motion_label()
	_camera_motion_button.grab_focus()
	_scroll.scroll_vertical = 0

func _go_menu() -> void:
	# 先解暂停再换场景：留着 paused=true 换过去，主菜单会整个静止。
	get_tree().paused = false
	_is_open = false
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
