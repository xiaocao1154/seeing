extends CanvasLayer
class_name PauseMenu

# ESC 暂停菜单：继续 / 设置 / 返回主菜单。
#
# 为什么值得单独做一个：这个游戏没有任何可见的 UI，玩家一旦卡住或想调音量，
# 只能 Alt+F4 或者回主菜单重进。展台上这是致命的。
#
# 暂停用 get_tree().paused，所以本节点必须是 PROCESS_MODE_ALWAYS，
# 否则一暂停它自己也停了，菜单就再也点不动——这是最常见的写法错误。

const COL_DIM := Color(0.012, 0.016, 0.020, 0.93)
const COL_BORDER := Color(0.23, 0.26, 0.29, 1.0)
const COL_TEXT := Color(0.66, 0.69, 0.72, 1.0)
const COL_BRIGHT := Color(0.84, 0.87, 0.90, 1.0)
const COL_CYAN := Color(0.29, 0.62, 0.71, 1.0)

var _root: Control
var _list: VBoxContainer
var _settings: VBoxContainer
var _camera_motion_button: Button
var _is_open: bool = false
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

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	# 死亡/通关的自动重载期间不要弹菜单，否则会打断 2 秒的黑屏过渡
	if get_tree().get_nodes_in_group("level_exits").is_empty() and get_tree().get_nodes_in_group("life_levels").is_empty():
		return
	var life := get_tree().get_first_node_in_group("life_levels") as LifeLevel
	if life != null and life.completed:
		return
	if _is_open:
		close()
	else:
		open()
	get_viewport().set_input_as_handled()

func open() -> void:
	if _is_open:
		return
	_is_open = true
	visible = true
	_show_list()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func close() -> void:
	if not _is_open:
		return
	_is_open = false
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if TlaInput.touch_enabled() else Input.MOUSE_MODE_CAPTURED

func _build() -> void:
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.color = COL_DIM
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var frame := Panel.new()
	frame.custom_minimum_size = Vector2(420.0, 340.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.024, 0.028, 0.96)
	sb.border_color = COL_BORDER
	sb.set_border_width_all(1)
	frame.add_theme_stylebox_override("panel", sb)
	_root.add_child(frame)
	frame.set_anchors_preset(Control.PRESET_CENTER)
	frame.offset_left = -210
	frame.offset_right = 210
	frame.offset_top = -170
	frame.offset_bottom = 170

	var title := Label.new()
	title.text = "PAUSED  /  暂停"
	title.add_theme_font_override("font", _font)
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", COL_BRIGHT)
	title.position = Vector2(28.0, 22.0)
	frame.add_child(title)

	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 10)
	_list.position = Vector2(28.0, 76.0)
	_list.size = Vector2(364.0, 180.0)
	frame.add_child(_list)

	_add_button(_list, "继续游戏  /  RESUME", close)
	_add_button(_list, "设置  /  SETTINGS", _show_settings)
	if get_tree().get_first_node_in_group("life_levels") is NeighborhoodLevel:
		_add_button(_list, "重新开始社区任务", _restart_neighborhood)
	_add_button(_list, "返回主菜单  /  MAIN MENU", _go_menu)

	_settings = VBoxContainer.new()
	_settings.add_theme_constant_override("separation", 14)
	_settings.position = Vector2(28.0, 76.0)
	_settings.size = Vector2(364.0, 220.0)
	_settings.visible = false
	frame.add_child(_settings)

	_build_settings()

	var hint := Label.new()
	hint.text = "ESC  返回游戏"
	hint.add_theme_font_override("font", _font)
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color(0.42, 0.46, 0.48, 1.0))
	hint.position = Vector2(28.0, 300.0)
	frame.add_child(hint)

func _restart_neighborhood() -> void:
	close()
	get_tree().reload_current_scene()

func _add_button(parent: VBoxContainer, text: String, cb: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.flat = true
	btn.focus_mode = Control.FOCUS_ALL
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.add_theme_font_override("font", _font)
	btn.add_theme_font_size_override("font_size", 17)
	btn.add_theme_color_override("font_color", COL_TEXT)
	btn.add_theme_color_override("font_hover_color", COL_BRIGHT)
	btn.add_theme_color_override("font_pressed_color", COL_CYAN)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		btn.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.set_border_width_all(1)
	focus.border_color = Color.WHITE
	btn.add_theme_stylebox_override("focus", focus)
	btn.pressed.connect(cb)
	parent.add_child(btn)
	return btn

func _build_settings() -> void:
	# 鼠标灵敏度
	_add_slider_row("鼠标灵敏度", 0.5, 3.0, 0.05,
		TlaConfig.perception.mouse_sensitivity / 0.0032,
		func(v: float) -> void:
			TlaConfig.perception.mouse_sensitivity = 0.0032 * v)

	# 主音量（总线 0 = Master）
	_add_slider_row("音量", -30.0, 0.0, 1.0,
		AudioServer.get_bus_volume_db(0),
		func(v: float) -> void:
			AudioServer.set_bus_volume_db(0, v))

	# 真实模式
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_settings.add_child(row)
	var lbl := Label.new()
	lbl.text = "真实模式"
	lbl.add_theme_font_override("font", _font)
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", COL_TEXT)
	row.add_child(lbl)

	var toggle := Button.new()
	toggle.flat = true
	toggle.focus_mode = Control.FOCUS_ALL
	toggle.add_theme_font_override("font", _font)
	toggle.add_theme_font_size_override("font_size", 14)
	toggle.text = "ON" if TlaInjury.realism else "OFF"
	toggle.add_theme_color_override("font_color",
		COL_CYAN if TlaInjury.realism else COL_TEXT)
	toggle.add_theme_color_override("font_hover_color", COL_BRIGHT)
	toggle.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	toggle.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	toggle.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	toggle.pressed.connect(func() -> void:
		var on := not TlaInjury.realism
		TlaInjury.set_realism(on)
		TlaProgress.set_realism(on)
		toggle.text = "ON" if on else "OFF"
		toggle.add_theme_color_override("font_color", COL_CYAN if on else COL_TEXT))
	row.add_child(toggle)

	_camera_motion_button = _add_button(_settings, "", _cycle_camera_motion)
	_camera_motion_button.tooltip_text = "点击切换镜头动效：关闭、低、中、高。"
	_camera_motion_button.focus_mode = Control.FOCUS_ALL
	var camera_focus := StyleBoxFlat.new()
	camera_focus.draw_center = false
	camera_focus.border_color = COL_CYAN
	camera_focus.set_border_width_all(1)
	_camera_motion_button.add_theme_stylebox_override("focus", camera_focus)

	var back := _add_button(_settings, "← 返回  /  BACK", _show_list)
	back.add_theme_font_size_override("font_size", 15)

func _cycle_camera_motion() -> void:
	TlaProgress.set_camera_motion((TlaProgress.camera_motion + 1) % TlaProgress.CAMERA_MOTION_LABELS.size())
	_camera_motion_button.text = "镜头动效    " + TlaProgress.camera_motion_label()

func _add_slider_row(label_text: String, min_v: float, max_v: float, step: float,
		value: float, cb: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_settings.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(110.0, 0.0)
	lbl.add_theme_font_override("font", _font)
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", COL_TEXT)
	row.add_child(lbl)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step
	slider.value = clampf(value, min_v, max_v)
	slider.custom_minimum_size = Vector2(190.0, 20.0)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(cb)
	row.add_child(slider)

func _show_list() -> void:
	_list.visible = true
	_settings.visible = false
	(_list.get_child(0) as Button).grab_focus()

func _show_settings() -> void:
	_list.visible = false
	_settings.visible = true
	_camera_motion_button.text = "镜头动效    " + TlaProgress.camera_motion_label()
	_camera_motion_button.grab_focus()

func _go_menu() -> void:
	# 先解暂停再换场景：留着 paused=true 换过去，主菜单会整个静止。
	get_tree().paused = false
	_is_open = false
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
