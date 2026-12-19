extends CanvasLayer
class_name LevelTransition

const UI := preload("res://scripts/ui/pixel_ui.gd")

# 关卡过渡：黑场 + 一句衔接台词。
#
# 为什么需要这个：之前通关是"停 3.2 秒 → 场景重载"。玩家看到的是
# 画面定住、然后突然换了个地方——他不知道自己是走出去了、还是被传送了。
# 这一作没有过场动画、没有旁白、没有加载画面，那这一句台词就是
# **唯一能证明"你还在同一条路上"的东西**。
#
# 层级安排：
#   layer 50 —— 在 HUD（1）之上、暂停菜单（100）之下
#   台词 Label 在 ColorRect 之后 add_child，所以画在黑场之上。
#   也就是说：画面先黑，字还留着，读完才切场景。顺序反了会像"先关灯再说话"。
#
# 不做打字机：HUD 的 story_line 已经有打字机，这里再来一次会显得吵。
# 过渡需要的是"安静地停一下"，不是"又一段话在跑"。

const COL_TEXT := UI.PAPER

var _fade: ColorRect
var _label: Label
var _fade_tween: Tween
var _label_tween: Tween

func _ready() -> void:
	layer = 50
	# 暂停不影响过渡：通关时如果玩家正好开着菜单，画面也该正常黑下去
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()

func _build() -> void:
	_fade = ColorRect.new()
	_fade.name = "Fade"
	_fade.color = Color(0.008, 0.011, 0.014, 1.0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)

	_label = Label.new()
	_label.name = "Line"
	_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	# 左右留白：1280 宽下正文一行能放 24 个汉字左右，再长就断得难看
	_label.offset_left = 140.0
	_label.offset_right = -140.0
	_label.offset_top = 40.0
	_label.offset_bottom = -40.0
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_override("font", UI.font())
	get_viewport().size_changed.connect(_layout)
	TlaProgress.comfort_changed.connect(_layout)
	_layout()
	_label.add_theme_color_override("font_color", COL_TEXT)
	# 字要"浮"在黑场上，不是"贴在"上面：一点点行距让它在屏幕上站得住
	_label.add_theme_constant_override("line_spacing", 10)
	_label.modulate.a = 0.0
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)

func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	_label.add_theme_font_size_override("font_size", UI.body(vp))
	_label.offset_left = roundf(vp.x * 0.11)
	_label.offset_right = -_label.offset_left

# 进关：从黑到透明。新场景的第一帧不该是"啪一下全亮"。
func fade_in(seconds: float = 0.9) -> void:
	_fade.color.a = 1.0
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.tween_property(_fade, "color:a", 0.0, seconds)

func fade_out(seconds: float = 0.9) -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.tween_property(_fade, "color:a", 1.0, seconds)

func show_line(text: String, seconds: float = 0.4) -> void:
	if text.is_empty():
		return
	_label.text = text
	if _label_tween != null and _label_tween.is_valid():
		_label_tween.kill()
	_label_tween = create_tween()
	_label_tween.tween_property(_label, "modulate:a", 1.0, seconds)

func hide_line(seconds: float = 0.5) -> void:
	if _label_tween != null and _label_tween.is_valid():
		_label_tween.kill()
	_label_tween = create_tween()
	_label_tween.tween_property(_label, "modulate:a", 0.0, seconds)

# 立刻全黑，不做动画。死亡重载用这个：死亡不该有"优雅的淡出"。
func snap_black() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	if _label_tween != null and _label_tween.is_valid():
		_label_tween.kill()
	_fade.color.a = 1.0
	_label.modulate.a = 0.0

# 立刻全透明。截图模式用：黑场会把照片拍成一片黑。
func clear_now() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	if _label_tween != null and _label_tween.is_valid():
		_label_tween.kill()
	_fade.color.a = 0.0
	_label.modulate.a = 0.0
