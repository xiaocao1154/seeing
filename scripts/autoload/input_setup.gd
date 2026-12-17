extends Node

# 全部输入动作在运行时用 Godot 具名常量绑定，避免手写数字键码与 project.godot 序列化差异。
# 键位对齐视觉重构适配规格 3.3。

signal touch_mode_changed(enabled: bool)

var _touch_enabled := false

func touch_enabled() -> bool:
	return _touch_enabled

func set_touch_enabled(enabled: bool) -> void:
	if enabled == _touch_enabled:
		return
	_touch_enabled = enabled
	touch_mode_changed.emit(enabled)

func _ready() -> void:
	# 触屏电脑默认仍用键鼠。移动浏览器也可用 --touch 模拟，便于同一版本回归。
	_touch_enabled = OS.has_feature("mobile") or OS.has_feature("web_android") \
		or OS.has_feature("web_ios") or OS.get_cmdline_user_args().has("--touch")
	_bind("move_up", [_key(KEY_W), _key(KEY_UP)])
	_bind("move_down", [_key(KEY_S), _key(KEY_DOWN)])
	_bind("move_left", [_key(KEY_A), _key(KEY_LEFT)])
	_bind("move_right", [_key(KEY_D), _key(KEY_RIGHT)])
	_bind("tap", [_mouse(MOUSE_BUTTON_LEFT), _key(KEY_1), _key(KEY_J)])
	_bind("heavy_tap", [_mouse(MOUSE_BUTTON_RIGHT), _key(KEY_2), _key(KEY_K)])
	_bind("drag", [_key(KEY_C)])
	# 真实模式：Shift 跑。沿墙摸行让给 C——跑和摸是互斥的两个状态，
	# 挤在同一个键上必然出事（按着摸行键想跑，结果越走越慢）。
	_bind("sprint", [_key(KEY_SHIFT)])
	_bind("trail", [_key(KEY_C)])
	_bind("sweep", [_key(KEY_X)])
	_bind("upper_guard", [_key(KEY_B)])
	_bind("stow_bag", [_key(KEY_H)])
	_bind("checklist_equip", [_key(KEY_G)])
	_bind("checklist_page", [_mouse(MOUSE_BUTTON_RIGHT)])
	_bind("checklist_read", [_mouse(MOUSE_BUTTON_LEFT)])
	_bind("place", [_key(KEY_E)])
	_bind("listen", [_key(KEY_Q)])
	_bind("rotate", [_key(KEY_R)])
	_bind("recall", [_key(KEY_F)])
	_bind("reposition", [_key(KEY_V)])
	var cancel_reposition := _key(KEY_V)
	cancel_reposition.shift_pressed = true
	_bind("reposition_cancel", [cancel_reposition])
	_bind("map", [_key(KEY_M)])
	_bind("notes", [_key(KEY_TAB)])
	_bind("fullscreen", [_key(KEY_F11)])

func _key(code: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	return e

func _mouse(button_index: int) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = button_index
	return e

func _bind(action: String, events: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for e in events:
		if not InputMap.event_is_action(e, action):
			InputMap.action_add_event(action, e)
