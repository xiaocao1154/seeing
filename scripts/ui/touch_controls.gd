extends CanvasLayer

const UI := preload("res://scripts/ui/pixel_ui.gd")

# 从按下到抬起，每根手指只认首次碰到的键，跨过其他键不会误触。
# 按住感知键时也能拖动转头，左手走路、右手边走边探，不必三指齐用。
const HOLD := [&"sweep", &"trail", &"listen", &"upper_guard"]
const MOVE := [&"move_left", &"move_right", &"move_up", &"move_down"]
const LABEL := {
	&"ui_cancel": "暂停", &"more": "更多", &"notes": "记录",
	&"sweep": "扫探", &"trail": "摸探", &"listen": "聆听",
	&"tap": "轻敲", &"heavy_tap": "重敲", &"place": "互动",
	&"recall": "回想", &"checklist_equip": "清单", &"upper_guard": "护身",
	&"reposition": "定位", &"reposition_cancel": "暂放", &"stow_bag": "收袋"
}
const INK := UI.PAPER
const RIM := Color("#8b9abb")
const DARK := Color("#101b32d7")
const DEAD_ZONE := 0.16

var _pad: Control
var _player: FirstPersonPlayer
var _hud: SystemHUD
var _level_id := 0
var _orientation: Reorientation
var _more := false
var _layout_state := -1
var _zones := {}
var _owners := {}
var _last_pos := {}
var _down := {}
var _stick_center := Vector2.ZERO
var _stick_radius := 0.0
var _knob := Vector2.ZERO
var _cell := 0.0
var _press_style := StyleBoxFlat.new()
var _style := StyleBoxFlat.new()

func _ready() -> void:
	layer = 9
	hide()
	_pad = Control.new()
	_pad.name = "TouchSurface"
	_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pad)
	_pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pad.draw.connect(_draw_pad)
	TlaInput.touch_mode_changed.connect(_mode_changed)
	get_viewport().size_changed.connect(_on_resize)
	_style.bg_color = DARK
	_style.border_color = RIM
	_press_style.bg_color = UI.LAMP
	_press_style.border_color = UI.LAMP

func setup(player: FirstPersonPlayer, level_id: int) -> void:
	_player = player
	_level_id = level_id
	_hud = get_tree().get_first_node_in_group("system_hud") as SystemHUD
	var life := get_tree().get_first_node_in_group("life_levels")
	if life != null:
		for child in life.get_children():
			if child is Reorientation:
				_orientation = child
				break
	_mode_changed(TlaInput.touch_enabled())

func _mode_changed(enabled: bool) -> void:
	_clear()
	set_process(enabled)
	set_process_input(enabled)
	_refresh()

func _on_resize() -> void:
	_clear()
	_refresh()

func _can_play() -> bool:
	return TlaInput.touch_enabled() and not get_tree().paused and is_instance_valid(_player) \
		and _player.is_physics_processing() and _player.is_processing_input() \
		and not (is_instance_valid(_hud) and _hud.notes_open())

func _process(_delta: float) -> void:
	_refresh()

func _refresh() -> void:
	if not _can_play():
		if visible:
			_clear()
			hide()
		return
	if not visible:
		show()
	var state := int(_more) + 2 * int(_player.checklist_open()) + 4 * int(_player.has_shopping_bag()) \
		+ 8 * int(_player.bag_stowed) + 16 * int(_disoriented()) + 32 * int(is_instance_valid(_player.checklist))
	if state != _layout_state:
		_layout_state = state
		_layout()

func _disoriented() -> bool:
	return is_instance_valid(_orientation) and _orientation.is_disoriented()

func _layout() -> void:
	var view := get_viewport().get_visible_rect().size
	if view.x < 1.0 or view.y < 1.0:
		return
	# 预留横屏刘海和手势条，两侧控制之间保留中央字幕区。
	var safe := Rect2(Vector2(view.x * 0.035, view.y * 0.04), Vector2(view.x * 0.93, view.y * 0.9))
	if OS.has_feature("mobile") and not OS.has_feature("web"):
		var pixels := Vector2(DisplayServer.window_get_size())
		if pixels.x > 0.0 and pixels.y > 0.0:
			var bounds := Rect2(DisplayServer.get_display_safe_area())
			var available := Rect2(bounds.position * view / pixels, bounds.size * view / pixels)
			if available.has_area() and safe.intersects(available):
				safe = safe.intersection(available)
	_cell = minf(safe.size.y * 0.155, safe.size.x * 0.088)
	var stride := _cell * 1.15
	var top_size := Vector2(_cell * 1.14, _cell * 0.9)
	_zones.clear()
	var life := _player.condition != null
	var card := _player.checklist_open()
	var header := [&"ui_cancel"]
	if not card:
		if life or _player.guard_enabled or is_instance_valid(_player.checklist):
			header.append(&"more")
		if is_instance_valid(_hud) and (_more or header.size() == 1):
			header.append(&"notes")
	for i in header.size():
		_zones[header[i]] = Rect2(safe.position + Vector2(i * (top_size.x + _cell * 0.14), 0), top_size)

	var upper: Array[StringName] = []
	var lower: Array[StringName] = []
	if card:
		lower.append(&"checklist_equip")
	elif _more:
		if _disoriented():
			upper.append_array([&"reposition", &"reposition_cancel"])
		if life:
			upper.append(&"recall")
		if _level_id == 21:
			lower.append(&"listen")
		elif _player.guard_enabled:
			lower.append(&"upper_guard")
		if _player.has_shopping_bag():
			lower.append(&"stow_bag")
		if is_instance_valid(_player.checklist):
			lower.append(&"checklist_equip")
	else:
		upper.append_array([&"sweep", &"trail"])
		if _level_id == 21:
			upper.append(&"upper_guard")
		elif life or _level_id == 10:
			upper.append(&"listen")
		lower.append_array([&"tap", &"heavy_tap"])
		if life or _level_id in [1, 8, 9, 10]:
			lower.append(&"place")
	for row in [lower, upper]:
		for i in row.size():
			var at := safe.end - Vector2.ONE * _cell - Vector2((row.size() - 1 - i) * stride, 0.0 if row == lower else stride)
			_zones[row[i]] = Rect2(at, Vector2.ONE * _cell)
	_stick_radius = _cell * 1.02
	_stick_center = Vector2(safe.position.x, safe.end.y) + Vector2(1, -1) * _stick_radius * 1.16
	for style: StyleBoxFlat in [_style, _press_style]:
		style.anti_aliasing = false
		style.set_corner_radius_all(3)
		style.set_border_width_all(maxi(1, roundi(_cell * 0.015)))
	_pad.queue_redraw()

func _draw_pad() -> void:
	if not visible or not is_instance_valid(_player):
		return
	var font := UI.font()
	var size := clampi(roundi(_cell * 0.32), 12, 36)
	for action: StringName in _zones:
		var rect: Rect2 = _zones[action]
		var pressed := _owners.values().has(action)
		var label: String = LABEL[action]
		if action == &"more" and _more:
			label = "返回"
		elif action == &"stow_bag" and _player.bag_stowed:
			label = "取袋"
		elif action == &"checklist_equip" and _player.checklist_open():
			label = "收起"
		_pad.draw_style_box(_press_style if pressed else _style, rect)
		var base := Vector2(rect.position.x, rect.get_center().y + (font.get_ascent(size) - font.get_descent(size)) * 0.5)
		_pad.draw_string(font, base, label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, size, UI.INK if pressed else INK)
		# 细短线表示可以持续按住，按下时整面反白。
		if HOLD.has(action):
			var mark := rect.get_center() + Vector2.DOWN * _cell * 0.247
			var half := Vector2.RIGHT * _cell * 0.118
			_pad.draw_line(mark - half, mark + half, UI.INK if pressed else RIM, maxf(1.0, _cell * 0.025), true)
	if _player.checklist_open():
		return
	var line := maxf(1.0, _cell * 0.018)
	_pad.draw_circle(_stick_center, _stick_radius, DARK)
	_pad.draw_arc(_stick_center, _stick_radius, 0.0, TAU, 64, UI.LAMP if _down.has(&"sprint") else RIM, line, true)
	var handle := _stick_center + _knob * _stick_radius * 0.72
	_pad.draw_circle(handle, _stick_radius * 0.33, UI.LAMP if _owners.values().has(&"move") else RIM, true, -1.0, true)
	if _down.has(&"sprint"):
		_pad.draw_arc(_stick_center, _stick_radius * 1.1, 0.0, TAU, 64, RIM, line, true)

func _input(event: InputEvent) -> void:
	if not _can_play():
		return
	if event is InputEventScreenTouch:
		if not event.pressed or event.canceled:
			if not _owners.has(event.index):
				return
			_release(event.index)
		elif not _start(event.index, event.position):
			return
	elif event is InputEventScreenDrag and _owners.has(event.index):
		_drag(event.index, event.position)
	else:
		return
	get_viewport().set_input_as_handled()

func _start(index: int, position: Vector2) -> bool:
	if _owners.has(index):
		_release(index)
	_refresh()
	for action: StringName in _zones:
		if (_zones[action] as Rect2).has_point(position):
			_button(index, position, action)
			return true
	# 卡片上的滑动直接交给已有的盲文清单处理。
	if _player.checklist_open():
		return false
	if position.distance_to(_stick_center) < _stick_radius * 1.5:
		if not _owners.values().has(&"move"):
			_claim(index, position, &"move")
			_move(position)
	elif not _owners.values().has(&"look"):
		_claim(index, position, &"look")
	return true

func _button(index: int, position: Vector2, action: StringName) -> void:
	if _owners.values().has(action):
		return
	if action == &"more":
		_release_holds()
		_more = not _more
	elif action == &"checklist_equip":
		_clear()
		_pulse(action)
		if _player.checklist_selected() and not _player.checklist_open():
			_pulse(&"checklist_page")
	elif action == &"ui_cancel" or action == &"notes":
		_clear()
		_pulse(action)
	else:
		if HOLD.has(action):
			_release_holds()
			_set_strength(&"sprint", 0.0)
		_claim(index, position, action)
		_set_strength(action, 1.0)
		_send(action, true)
		if _more and not HOLD.has(action) and action != &"stow_bag":
			_more = false
	_refresh()

func _claim(index: int, position: Vector2, action: StringName) -> void:
	_owners[index] = action
	_last_pos[index] = position
	_pad.queue_redraw()

func _drag(index: int, position: Vector2) -> void:
	var action: StringName = _owners[index]
	if action == &"move":
		_move(position)
	elif action == &"look" or (HOLD.has(action) and not _owners.values().has(&"look")):
		var delta := position - Vector2(_last_pos[index])
		_player.look_by(delta * (1280.0 / maxf(1.0, get_viewport().get_visible_rect().size.x)))
	_last_pos[index] = position

func _move(position: Vector2) -> void:
	var direction := (position - _stick_center) / maxf(1.0, _stick_radius)
	var distance := direction.length()
	_knob = direction.limit_length(1.0)
	# 把摇杆死区换算成 InputMap 的径向死区，过中心时不会漂移。
	var strength := clampf((distance - DEAD_ZONE) / (1.0 - DEAD_ZONE), 0.0, 1.0)
	var value := direction.normalized() * lerpf(0.5, 1.0, strength) if strength > 0.0 else Vector2.ZERO
	_set_strength(&"move_left", -value.x)
	_set_strength(&"move_right", value.x)
	_set_strength(&"move_up", -value.y)
	_set_strength(&"move_down", value.y)
	var run := distance > (1.04 if _down.has(&"sprint") else 1.19)
	for held: StringName in HOLD:
		run = run and not _down.has(held)
	_set_strength(&"sprint", 1.0 if run else 0.0)
	_pad.queue_redraw()

func _set_strength(action: StringName, strength: float) -> void:
	if strength > 0.0:
		if not _down.has(action) and Input.is_action_pressed(action):
			return
		_down[action] = true
		Input.action_press(action, strength)
	elif _down.erase(action):
		Input.action_release(action)

# 盲杖、门牌等既有逐帧查询，也有接收事件的对象，两条路径必须对应同一次触摸。
func _send(action: StringName, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	get_viewport().push_input(event, true)

func _pulse(action: StringName) -> void:
	_send(action, true)
	_send(action, false)

func _release(index: int) -> void:
	var action: StringName = _owners[index]
	_owners.erase(index)
	_last_pos.erase(index)
	if action == &"move":
		_knob = Vector2.ZERO
		for direction: StringName in MOVE:
			_set_strength(direction, 0.0)
		_set_strength(&"sprint", 0.0)
	elif action != &"look":
		_set_strength(action, 0.0)
		_send(action, false)
	_pad.queue_redraw()

func _release_holds() -> void:
	for index: int in _owners.keys():
		if HOLD.has(_owners[index]):
			_release(index)

func _clear() -> void:
	# 仅释放本层曾经按下的动作，不清空外接键盘或其他控制器。
	for action: StringName in _down:
		Input.action_release(action)
	_down.clear()
	_owners.clear()
	_last_pos.clear()
	_knob = Vector2.ZERO
	_more = false
	_layout_state = -1
	if is_instance_valid(_player) and is_instance_valid(_player.checklist):
		_player.checklist.cancel_reading()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_clear()
		hide()
	elif what == NOTIFICATION_UNPAUSED and is_node_ready():
		_refresh()

func _exit_tree() -> void:
	_clear()
