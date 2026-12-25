extends Node

# 全部输入动作在运行时用 Godot 具名常量绑定，避免手写数字键码与 project.godot 序列化差异。
# 键位对齐视觉重构适配规格 3.3。

signal touch_mode_changed(enabled: bool)

var _touch_enabled := false
var _key_pattern := RegEx.new()
const TOUCH_LABELS := {
	"E": "互动", "Q": "聆听", "C": "摸探", "X": "扫探", "F": "回想",
	"G": "清单", "V": "定位", "H": "收袋", "B": "护身", "J": "轻敲", "K": "重敲",
	"Shift+V": "暂放", "Shift": "摇杆推过外圈", "Tab": "记录", "TAB": "记录", "Esc": "暂停",
	"鼠标左键": "轻敲", "鼠标右键": "重敲", "左键": "轻敲", "右键": "重敲"
}

func prompt(value: String) -> String:
	if not _touch_enabled:
		return value
	var s := value.replace("Shift + V", "Shift+V").replace("WASD", "摇杆")
	if s.contains("清单"):
		s = s.replace("G 换清单，右键打开", "点「更多」，再点「清单」")
		s = s.replace("按 G 收起清单", "点「收起」").replace("按 G 换回盲杖", "点「收起」换回盲杖")
		s = s.replace("右键开合", "点清单开合").replace("按住左键", "在纸上按住")
	s = s.replace("按 F 回想", "在「更多」点「回想」")
	s = s.replace("Shift+V 暂放", "点「暂放」")
	var pos := 0
	var result := ""
	for hit in _key_pattern.search_all(s):
		result += s.substr(pos, hit.get_start() - pos) + "「" + String(TOUCH_LABELS[hit.get_string()]) + "」"
		pos = hit.get_end()
	result += s.substr(pos)
	for key in ["扫探", "摸探", "聆听", "轻敲", "重敲", "互动", "回想"]:
		result = result.replace("「%s」 %s" % [key, key], "「%s」" % key)
	return result

func touch_enabled() -> bool:
	return _touch_enabled

func set_touch_enabled(enabled: bool) -> void:
	if enabled == _touch_enabled:
		return
	_touch_enabled = enabled
	touch_mode_changed.emit(enabled)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_key_pattern.compile("(?<![A-Za-z0-9])(Shift[+]V|Shift|TAB|Tab|Esc|鼠标左键|鼠标右键|左键|右键|[EQCXFGVHBJK])(?![A-Za-z0-9])")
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
	# Shift 跑。沿墙摸行让给 C——跑和摸是互斥的两个状态，
	# 挤在同一个键上必然出事（按着摸行键想跑，结果越走越慢）。
	_bind("sprint", [_key(KEY_SHIFT)])
	_bind("brake", [_key(KEY_SPACE)])
	_bind("turn_left", [_key(KEY_COMMA)])
	_bind("turn_right", [_key(KEY_PERIOD)])
	_bind("field_guide", [_key(KEY_I)])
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

func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST or not is_inside_tree():
		return
	# 系统返回键和屏幕暂停键保持一致，阅读面板优先处理。
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = &"ui_cancel"
		event.pressed = pressed
		get_viewport().push_input(event, true)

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
