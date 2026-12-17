extends CanvasLayer
class_name SystemHUD

# 极简 HUD，六件东西，各占一角，互不重叠：
#   (1) 左上：当前目标（进关亮 8 秒后淡出，不常驻）
#   (2) 中央：准星小白点
#   (3) 左下：打字机——手能摸到的事
#   (4) 右下：当前行动状态（切换时亮 1.2 秒）
#   (5) 右下：肢体读数（真实模式专属）
#   (6) Tab ：我的记录（环境记录 + 已解锁笔记 + 进度）
#
# 不做小地图、不做屏外箭头、不做常驻任务清单、不做血条。
# 屏幕上的每一块信息都必须对应主角身上的一件事，不对应的删掉。

const MESSAGES_PATH := "res://data/system_messages.json"

var _label: Label
var _reticle: ColorRect
var _hint: Label
var _banner: Label          # 到了 / 停一下 大字
var _subtitle: Label        # 剧情关台词
var _death_veil: ColorRect
var _injury: Label          # 真实模式：肢体状态
var _goal: Label            # 当前目标
var _action: Label          # 当前行动状态
var _toast: Label           # 记录解锁的极淡闪行
var _notes_layer: Control   # Tab 面板
var _notes_box: VBoxContainer
var _notes_scroll: ScrollContainer
var _notes_close: Button
var _prior_mouse := Input.MOUSE_MODE_VISIBLE
var _timer: Timer
var _lines: Array[String] = []
var _durations: Array[float] = []
# 进关开场只播这四条：杖在手里 → 第一次敲 → 回声回来 → 今天要办的事。
# 旧版是"SENSORY INPUT CORRUPTED / VISUAL CHANNEL OFFLINE"，那是把主角当设备。
var _play_order: Array[String] = [
	"common_cane_in_hand",
	"ch1_first_tap",
	"ch1_metal_far",
	"common_goal_today",
]
var _line_index: int = 0
var _char_index: int = 0
var _pause_ticks: int = 0
var _goal_tween: Tween
var _action_tween: Tween
var _subtitle_tween: Tween
var street_mode: bool = false
var show_goal_banner := true

func _ready() -> void:
	add_to_group("system_hud")
	if not street_mode:
		_load_messages()
	_build_reticle()
	_reticle.visible = TlaProgress.center_dot
	_build_terminal()
	_build_goal()
	_build_action()
	_build_toast()
	if not street_mode:
		_build_playtest_hint()
	_build_banner()
	_build_injury()
	_build_notes()
	_layout()
	# 全屏/窗口切换（F11）会改视口尺寸，准星和终端必须跟着重排，否则切一次就错位
	get_viewport().size_changed.connect(_layout)
	TlaProgress.comfort_changed.connect(_layout)
	TlaInput.touch_mode_changed.connect(func(_enabled: bool) -> void: _layout())
	_timer = Timer.new()
	_timer.process_mode = Node.PROCESS_MODE_PAUSABLE
	_timer.wait_time = 0.045
	_timer.one_shot = false
	add_child(_timer)
	_timer.timeout.connect(_on_tick)
	_timer.start()
	TlaEvents.system_message.connect(_on_system_message)
	TlaEvents.level_completed.connect(_on_level_completed)
	TlaEvents.player_died.connect(_on_player_died)
	TlaEvents.story_line.connect(_on_story_line)
	TlaEvents.goal_changed.connect(set_goal)
	TlaEvents.action_changed.connect(_on_action_changed)
	TlaEvents.tactile_feedback.connect(_show_action_text)
	TlaEvents.note_added.connect(_on_note_added)

func _on_system_message(text: String, _priority: int) -> void:	# 让当前队列让位给这条即时播报，保证解谜反馈一定被看到。
	_lines.clear()
	_durations.clear()
	_lines.append(TlaInput.prompt(text))
	_durations.append(2400.0)
	_line_index = 0
	_char_index = 0
	_pause_ticks = 0
	if _label != null:
		_label.text = ""

func _load_messages() -> void:
	if FileAccess.file_exists(MESSAGES_PATH):
		var raw: String = FileAccess.get_file_as_string(MESSAGES_PATH)
		var parsed: Variant = JSON.parse_string(raw)
		if parsed is Dictionary:
			var root: Dictionary = parsed
			var by_id: Dictionary = {}
			for key in root.keys():
				var group: Variant = root[key]
				if not group is Array:
					continue
				var entries: Array = group
				for item in entries:
					if item is Dictionary:
						var entry: Dictionary = item
						if entry.has("id") and entry.has("text"):
							by_id[String(entry["id"])] = entry
			for id in _play_order:
				if by_id.has(id):
					var entry: Dictionary = by_id[id]
					_lines.append(TlaInput.prompt(String(entry["text"])))
					var ms: float = 2200.0
					if entry.has("display_duration_ms"):
						ms = float(entry["display_duration_ms"])
					_durations.append(ms)
	if _lines.is_empty():
		_lines.append("杖在手里。")
		_lines.append("杖头敲下去。回来了。")
		_durations.append(2200.0)
		_durations.append(2200.0)
		push_warning("系统文字 JSON 不可用，HUD 使用兜底文案：%s" % MESSAGES_PATH)

func _build_reticle() -> void:
	var dot := ColorRect.new()
	dot.name = "Reticle"
	dot.color = TlaConfig.visual.reticle_color
	dot.size = Vector2(3.0, 3.0)
	# Control 默认 mouse_filter 是 STOP，会吃掉鼠标移动事件
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dot)
	_reticle = dot

func _build_terminal() -> void:
	_label = Label.new()
	_label.name = "SystemTerminal"
	_label.add_theme_font_override("font", TlaFont.cjk())
	_label.add_theme_font_size_override("font_size", 15)
	_label.modulate = Color(0.62, 0.78, 0.82, 1.0)
	if street_mode:
		_label.modulate = Color("#d1d1d1")
		_outline(_label)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)

# (1) 当前目标：一句，左上，亮 8 秒淡出。
# 刻意不做常驻清单——常驻的目标列表会把"走路"变成"清任务"。
func _build_goal() -> void:
	_goal = Label.new()
	_goal.name = "GoalLine"
	_goal.add_theme_font_override("font", TlaFont.cjk())
	_goal.add_theme_font_size_override("font_size", 13)
	_goal.modulate = Color(0.72, 0.72, 0.72, 0.0) if street_mode else Color(0.42, 0.45, 0.49, 0.0)
	if street_mode:
		_outline(_goal)
	_goal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_goal)

func set_goal(text: String) -> void:
	if _goal == null:
		return
	_goal.text = TlaInput.prompt(text if street_mode else "目标 · " + text)
	if _goal_tween != null and _goal_tween.is_valid():
		_goal_tween.kill()
	if not show_goal_banner:
		return
	_goal_tween = create_tween()
	_goal_tween.tween_property(_goal, "modulate:a", 0.95, 0.5)
	_goal_tween.tween_interval(4.7 if street_mode else 8.0)
	_goal_tween.tween_property(_goal, "modulate:a", 0.0, 0.6 if street_mode else 1.6)

# (4) 当前行动状态：只在切换时出现 1.2 秒。
func _build_action() -> void:
	_action = Label.new()
	_action.name = "ActionState"
	_action.add_theme_font_override("font", TlaFont.cjk())
	_action.add_theme_font_size_override("font_size", 12)
	_action.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_action.modulate = Color(0.29, 0.62, 0.71, 0.0)
	if street_mode:
		_action.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_action.modulate = Color(0.83, 0.83, 0.83, 0.0)
		_action.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_outline(_action)
	_action.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_action)

const ACTION_TEXT: Dictionary = {
	&"walk": "走",
	&"trail": "沿墙",
	&"sweep": "扫探",
	&"tap": "敲",
	&"heavy": "重敲",
	&"read": "摸字",
}

func _on_action_changed(state: StringName) -> void:
	if _action == null or street_mode:
		return
	var text: String = String(ACTION_TEXT.get(state, ""))
	if text.is_empty():
		return
	_show_action_text(text)

func _show_action_text(text: String) -> void:
	_action.text = TlaInput.prompt(text)
	if _action_tween != null and _action_tween.is_valid():
		_action_tween.kill()
	_action_tween = create_tween()
	_action_tween.tween_property(_action, "modulate:a", 1.0, 0.10)
	_action_tween.tween_interval(0.9)
	_action_tween.tween_property(_action, "modulate:a", 0.0, 0.5)

# 解锁记录时的极淡闪行，右上角。不打断操作。
func _build_toast() -> void:
	_toast = Label.new()
	_toast.name = "NoteToast"
	_toast.add_theme_font_override("font", TlaFont.cjk())
	_toast.add_theme_font_size_override("font_size", 12)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_toast.modulate = Color(0.72, 0.63, 0.29, 0.0)
	if street_mode:
		_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_toast.modulate = Color(0.67, 0.67, 0.67, 0.0)
		_outline(_toast)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast)

func _on_note_added(title: String) -> void:
	if _toast == null:
		return
	_toast.text = "记下了 · " + title
	var tw := create_tween()
	tw.tween_property(_toast, "modulate:a", 0.8, 0.35)
	tw.tween_interval(2.6)
	tw.tween_property(_toast, "modulate:a", 0.0, 0.9)

# 按当前视口重排 HUD，并按分辨率等比放大。
# 全屏 2560×1600 时，1280×720 设计的 3px 准星和 15px 字只剩三分之一大小，
# 准星会彻底看不见、提示字会读不动，所以必须跟着分辨率走。
func _layout() -> void:
	var vp: Vector2 = get_viewport().size
	var scale := (clampf(minf(vp.x / 1280.0, vp.y / 720.0), 0.73, 2.1)
		if street_mode else clampf(vp.y / 900.0, 1.0, 2.2))
	if _reticle != null:
		# 3.5 而不是 3：1600p 下 3px 折算成实际尺寸约 0.4mm，等于没有准星
		_reticle.size = Vector2(3.5, 3.5) * scale
		_reticle.position = vp * 0.5 - _reticle.size * 0.5
	if _label != null:
		_label.add_theme_font_size_override("font_size", int(round(15.0 * scale)))
		_label.position = Vector2(32.0 * scale, vp.y - 56.0 * scale)
	if _goal != null:
		_goal.add_theme_font_size_override("font_size", roundi((16.0 if street_mode else 13.0) * scale))
		_goal.position = Vector2(32.0 * scale, 30.0 * scale)
	if _action != null:
		_action.add_theme_font_size_override("font_size", roundi((16.0 if street_mode else 12.0) * scale))
		_action.size = Vector2(vp.x * 0.3, 20.0 * scale)
		var x := 32.0 * scale if street_mode else vp.x - 32.0 * scale - vp.x * 0.3
		_action.position = Vector2(x, vp.y - (103.0 if street_mode else 74.0) * scale)
	if _toast != null:
		_toast.add_theme_font_size_override("font_size", int(round(12.0 * scale)))
		_toast.size = Vector2(vp.x * 0.6, 20.0 * scale)
		var x := 32.0 * scale if street_mode else vp.x - 32.0 * scale - vp.x * 0.6
		_toast.position = Vector2(x, (59.0 if street_mode else 30.0) * scale)
	if _hint != null:
		_hint.add_theme_font_size_override("font_size", int(round(13.0 * scale)))
		_hint.position = Vector2(32.0 * scale, 58.0 * scale)
	if _death_veil != null:
		_death_veil.position = Vector2.ZERO
		_death_veil.size = vp
	if _banner != null:
		_banner.add_theme_font_size_override("font_size", int(round(34.0 * scale)))
		_banner.size = Vector2(vp.x, 140.0 * scale)
		_banner.position = Vector2(0.0, vp.y * 0.30)
	if _subtitle != null:
		_subtitle.add_theme_font_size_override("font_size", int(round(21.0 * scale)))
		_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_subtitle.size = Vector2(vp.x * 0.70, 108.0 * scale)
		_subtitle.position = Vector2(vp.x * 0.15, vp.y * 0.72)
	if _injury != null:
		_injury.add_theme_font_size_override("font_size", int(round(12.0 * scale)))
		_injury.size = Vector2(vp.x * 0.34, 22.0 * scale)
		_injury.position = Vector2(vp.x - 32.0 * scale - vp.x * 0.34,
			vp.y - 40.0 * scale)
	if _notes_layer != null:
		_notes_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var touch := TlaInput.touch_enabled()
	if _hint != null:
		_hint.visible = not touch
	if touch:
		var unit := clampf(vp.y / 410.0, 0.9, 2.8)
		_goal.position = Vector2(16 * unit, vp.y * 0.19)
		_goal.size = Vector2(vp.x * 0.42, 0)
		_goal.add_theme_font_size_override("font_size", roundi(15 * unit))
		_toast.position = Vector2(16 * unit, vp.y * 0.34)
		_toast.size = Vector2(vp.x * 0.46, 0)
		_toast.add_theme_font_size_override("font_size", roundi(13 * unit))
		_action.position = Vector2(16 * unit, vp.y * 0.43)
		_action.size = Vector2(vp.x * 0.36, 0)
		_action.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_action.add_theme_font_size_override("font_size", roundi(14 * unit))
		_label.size = Vector2(vp.x * 0.39, 0)
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label.position = vp * Vector2(0.285, 0.685)
		_label.add_theme_font_size_override("font_size", roundi(14 * unit))
		_subtitle.size = Vector2(vp.x * 0.44, 0)
		_subtitle.position = vp * Vector2(0.255, 0.51)
		_subtitle.add_theme_font_size_override("font_size", roundi(17 * unit))
		_injury.position = Vector2(16 * unit, vp.y * 0.53)
		_injury.size = Vector2(vp.x * 0.3, 0)
		for label in [_label, _action, _goal, _toast, _injury]:
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if TlaProgress.larger_text:
		for label: Label in [_label, _goal, _action, _toast, _subtitle, _injury]:
			label.add_theme_font_size_override("font_size", roundi(label.get_theme_font_size("font_size") * 1.22))

# 旧关开场只提示眼下用得到的感知动作，完整键位留在菜单。
func _build_playtest_hint() -> void:
	var hint := Label.new()
	hint.name = "PlaytestHint"
	hint.add_theme_font_override("font", TlaFont.cjk())
	hint.add_theme_font_size_override("font_size", 13)
	hint.modulate = Color(0.76, 0.76, 0.76, 0.9)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.text = "左右键 敲击  ·  C 摸探"
	add_child(hint)
	_hint = hint
	# 淡出后清除节点引用，让视口缩放无需判断已释放的组件。
	hint.tree_exited.connect(func() -> void: _hint = null)
	var tween := create_tween()
	tween.tween_interval(5.0)
	tween.tween_property(hint, "modulate:a", 0.0, 1.2)
	tween.tween_callback(hint.queue_free)

# 通关 / 死亡 / 剧情字幕。三者共用一套字号缩放，但不共用打字机：
# 打字机是"手在摸"，这些是"事情发生了"，必须立刻整句出现。
func _build_banner() -> void:
	var veil := ColorRect.new()
	veil.name = "DeathVeil"
	veil.color = Color(0.01, 0.012, 0.02, 1.0)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.modulate.a = 0.0
	add_child(veil)
	_death_veil = veil

	var font := TlaFont.cjk()

	_banner = Label.new()
	_banner.name = "EventBanner"
	_banner.add_theme_font_override("font", font)
	_banner.add_theme_font_size_override("font_size", 34)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.modulate = Color(0.86, 0.72, 0.38, 0.0)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_banner)

	_subtitle = Label.new()
	_subtitle.name = "StorySubtitle"
	_subtitle.add_theme_font_override("font", font)
	_subtitle.add_theme_font_size_override("font_size", 21)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.modulate = Color(0.72, 0.88, 0.92, 0.0)
	_subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_outline(_subtitle)
	add_child(_subtitle)

func _outline(label: Label) -> void:
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.92))
	label.add_theme_constant_override("outline_size", 4)

# 真实模式专属：右下一行肢体状态。
# 刻意不做血条——一排数字比一条红条更"冷"，也更像身体自己的读数，
# 和这个游戏"靠身体活"的调子对得上。
func _build_injury() -> void:
	_injury = Label.new()
	_injury.name = "InjuryPanel"
	_injury.add_theme_font_override("font", TlaFont.cjk())
	_injury.add_theme_font_size_override("font_size", 12)
	_injury.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_injury.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_injury.modulate = Color(0.46, 0.62, 0.66, 0.85)
	add_child(_injury)
	if street_mode:
		_outline(_injury)
	TlaInjury.states_changed.connect(_refresh_injury)
	_refresh_injury()

func _refresh_injury() -> void:
	if _injury == null:
		return
	var worst: float = minf(TlaInjury.head, minf(TlaInjury.torso, TlaInjury.leg))
	_injury.visible = TlaInjury.realism and (not street_mode or worst < 99.5)
	if not _injury.visible:
		return
	if street_mode:
		_injury.text = "伤势  头 %d  躯干 %d  腿 %d" % [
			roundi(TlaInjury.head), roundi(TlaInjury.torso), roundi(TlaInjury.leg)]
		_injury.modulate = Color(0.91, 0.91, 0.91, 0.93)
		return
	_injury.text = "REALISM   " + TlaInjury.summary()
	if worst < 40.0:
		_injury.modulate = Color(0.92, 0.34, 0.30, 0.95)   # 红：伤重
	elif worst < 70.0:
		_injury.modulate = Color(0.86, 0.62, 0.32, 0.90)   # 琥珀：带伤
	else:
		_injury.modulate = Color(0.46, 0.62, 0.66, 0.85)

# --- (6) 我的记录 ---------------------------------------------------------
# 不是"档案"，不是"日志"。就是一个人记事的小本子：
# 今天要办什么、记住了什么、走到哪了。
func _build_notes() -> void:
	_notes_layer = Control.new()
	_notes_layer.name = "NotesLayer"
	_notes_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_notes_layer.visible = false
	add_child(_notes_layer)

	var dim := ColorRect.new()
	dim.color = Color("#0b0b0b")
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_notes_layer.add_child(dim)

	var title := Label.new()
	title.text = "我的记录"
	title.add_theme_font_override("font", TlaFont.cjk())
	title.add_theme_font_size_override("font_size", 23)
	title.position = Vector2(26, 18)
	_notes_layer.add_child(title)
	_notes_close = Button.new()
	_notes_close.name = "CloseNotes"
	_notes_close.text = "回到游戏" if TlaInput.touch_enabled() else "返回   Tab / Esc"
	_notes_close.add_theme_font_override("font", TlaFont.cjk())
	_notes_close.add_theme_font_size_override("font_size", 17)
	_notes_close.add_theme_color_override("font_color", Color("#101010"))
	_notes_close.add_theme_color_override("font_focus_color", Color("#101010"))
	_notes_close.add_theme_color_override("font_hover_color", Color("#101010"))
	var face := StyleBoxFlat.new()
	face.bg_color = Color("#efeeeb")
	face.set_corner_radius_all(22)
	for state in ["normal", "focus", "hover", "pressed"]:
		_notes_close.add_theme_stylebox_override(state, face)
	_notes_layer.add_child(_notes_close)
	_notes_close.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_notes_close.offset_left = -196
	_notes_close.offset_right = -24
	_notes_close.offset_top = 12
	_notes_close.offset_bottom = 58
	_notes_close.pressed.connect(_toggle_notes)
	_notes_scroll = ScrollContainer.new()
	_notes_layer.add_child(_notes_scroll)
	_notes_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_notes_scroll.offset_left = 26
	_notes_scroll.offset_right = -24
	_notes_scroll.offset_top = 74
	_notes_scroll.offset_bottom = -18
	_notes_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_notes_box = VBoxContainer.new()
	_notes_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_notes_box.add_theme_constant_override("separation", 8)
	_notes_scroll.add_child(_notes_box)

func _rebuild_notes() -> void:
	if _notes_box == null:
		return
	for c in _notes_box.get_children():
		_notes_box.remove_child(c)
		c.queue_free()

	_line_in_notes("今天", Color("#f0eeea"), 13)
	var goal_text: String = ""
	if _goal != null:
		goal_text = _goal.text.replace("目标 · ", "")
	if goal_text.is_empty():
		goal_text = TlaProgress.level_title(TlaProgress.selected_level)
	_line_in_notes("    " + goal_text, Color("#cecbc6"), 13)
	_line_in_notes("", Color("#cecbc6"), 6)

	_line_in_notes("记住的", Color("#f0eeea"), 13)
	if TlaNotes.found.is_empty():
		_line_in_notes("    （还没有。走过去，摸过，才算记住。）", Color("#a2a09a"), 12)
	else:
		for t in TlaNotes.found:
			_line_in_notes("    · " + String(t), Color("#cecbc6"), 13)
	_line_in_notes("", Color("#cecbc6"), 6)

	_line_in_notes("走到哪了", Color("#f0eeea"), 13)
	var count := 0
	var levels := TlaProgress.playable_levels()
	for id in levels:
		if TlaProgress.is_completed(id) or (id == 100 and TlaProgress.story_completed):
			count += 1
	_line_in_notes("    已走完 %d / %d 段" % [count, levels.size()], Color("#cecbc6"), 13)
	_line_in_notes("小本子", Color("#f0eeea"), 13)
	for i in range(TlaNotes.NOTES.size()):
		var n: Dictionary = TlaNotes.NOTES[i]
		if TlaNotes.is_unlocked(i):
			_line_in_notes("    " + String(n["title"]), Color("#cecbc6"), 12)
			_line_in_notes("        " + String(n["body"]), Color("#bbb9b4"), 11)
		else:
			_line_in_notes("    — — —", Color("#3A4048"), 12)

func _line_in_notes(text: String, col: Color, size: int) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", TlaFont.cjk())
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size + (8 if TlaProgress.larger_text else 4))
	l.add_theme_color_override("font_color", col)
	_notes_box.add_child(l)

func _toggle_notes() -> void:
	if _notes_layer == null:
		return
	if _notes_layer.visible:
		_notes_layer.hide()
		Input.mouse_mode = _prior_mouse
		get_tree().paused = false
		process_mode = Node.PROCESS_MODE_INHERIT
	elif not get_tree().paused:
		_prior_mouse = Input.mouse_mode
		_notes_close.text = "回到游戏" if TlaInput.touch_enabled() else "返回   Tab / Esc"
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		process_mode = Node.PROCESS_MODE_ALWAYS
		get_tree().paused = true
		_rebuild_notes()
		_notes_layer.show()
		_notes_scroll.scroll_vertical = 0
		_notes_close.grab_focus()

func notes_open() -> bool:
	return _notes_layer != null and _notes_layer.visible

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("notes") or (notes_open() and event.is_action_pressed("ui_cancel")):
		_toggle_notes()
		get_viewport().set_input_as_handled()
	elif notes_open() and event is InputEventKey and event.pressed:
		if event.keycode in [KEY_PAGEUP, KEY_PAGEDOWN, KEY_UP, KEY_DOWN]:
			var distance := int(_notes_scroll.size.y * 0.8) if event.keycode in [KEY_PAGEUP, KEY_PAGEDOWN] else 44
			_notes_scroll.scroll_vertical += distance if event.keycode in [KEY_DOWN, KEY_PAGEDOWN] else -distance
			get_viewport().set_input_as_handled()

func _show_banner(text: String, col: Color, hold: float) -> void:
	if _banner == null:
		return
	_banner.text = text
	_banner.modulate = Color(col.r, col.g, col.b, 0.0)
	var tween := create_tween()
	tween.tween_property(_banner, "modulate:a", 1.0, 0.35)
	tween.tween_interval(hold)
	tween.tween_property(_banner, "modulate:a", 0.0, 0.7)

func _on_level_completed(_level_id: int, _style: StringName) -> void:
	# 不写 "SECTOR CLEARED"——没人走完一段路会对自己说"区块已清除"。
	_show_banner("到了", Color(0.92, 0.78, 0.42), 2.4)

func _on_player_died(reason: String, _kind: String) -> void:
	if _death_veil != null:
		var veil_tween := create_tween()
		veil_tween.tween_property(_death_veil, "modulate:a", 0.88, 0.5)
	_show_banner("停一下\n" + reason, Color(0.78, 0.86, 0.90), 2.2)

func _on_story_line(text: String, duration: float) -> void:
	if _subtitle == null:
		return
	if _subtitle_tween != null and _subtitle_tween.is_valid():
		_subtitle_tween.kill()
	_subtitle.text = TlaInput.prompt(text)
	_subtitle.modulate = Color(0.91, 0.91, 0.91, 0.0) if street_mode else Color(0.72, 0.88, 0.92, 0.0)
	_subtitle_tween = create_tween()
	_subtitle_tween.tween_property(_subtitle, "modulate:a", 1.0, 0.28)
	_subtitle_tween.tween_interval(maxf(duration, 0.1))
	_subtitle_tween.tween_property(_subtitle, "modulate:a", 0.0, 0.45)

func _on_tick() -> void:
	if _pause_ticks > 0:
		_pause_ticks -= 1
		return
	if _line_index >= _lines.size():
		return
	var current: String = _lines[_line_index]
	_char_index += 1
	_label.text = current.substr(0, _char_index)
	if _char_index >= current.length():
		var typed_ms: float = float(current.length()) * _timer.wait_time * 1000.0
		var remain_ms: float = maxf(0.0, _durations[_line_index] - typed_ms)
		_pause_ticks = int(remain_ms / (_timer.wait_time * 1000.0))
		_line_index += 1
		_char_index = 0
