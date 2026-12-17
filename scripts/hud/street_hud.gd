extends CanvasLayer

const WHITE := Color("#ededed")
const CAPTION := Color("#d1d1d1")

var _thought_row: Control
var _thought: Label
var _brain: Control
var _prompt_panel: PanelContainer
var _prompt_row: HBoxContainer
var _prompt_key: Label
var _prompt: Label
var _prompt_text := ""
var _raw_thought := ""
var _covered := false

class BrainMark extends Control:
	const OUTLINE := [
		Vector2(19, 42), Vector2(18, 36), Vector2(14, 34), Vector2(9, 34),
		Vector2(5, 31), Vector2(4, 26), Vector2(6, 21), Vector2(6, 16),
		Vector2(9, 12), Vector2(14, 10), Vector2(17, 6), Vector2(22, 5),
		Vector2(25, 7), Vector2(29, 5), Vector2(34, 6), Vector2(37, 10),
		Vector2(42, 12), Vector2(45, 16), Vector2(45, 21), Vector2(47, 25),
		Vector2(46, 31), Vector2(41, 34), Vector2(35, 33),
		Vector2(32, 36), Vector2(26, 36), Vector2(23, 42),
	]
	const LEFT_FOLD := [
		Vector2(14, 10), Vector2(17, 14), Vector2(16, 19), Vector2(12, 22),
		Vector2(12, 27), Vector2(15, 29), Vector2(19, 29),
	]
	const MID_FOLD := [
		Vector2(25, 7), Vector2(23, 12), Vector2(23, 17), Vector2(27, 21),
		Vector2(25, 26), Vector2(24, 30), Vector2(26, 36),
	]
	const RIGHT_FOLD := [
		Vector2(37, 10), Vector2(34, 14), Vector2(33, 19), Vector2(36, 22),
		Vector2(40, 22), Vector2(42, 25), Vector2(41, 29),
	]

	func _draw() -> void:
		var factor := minf(size.x / 50.0, size.y / 48.0)
		draw_set_transform(Vector2(0, 1.0), 0.0, Vector2.ONE * factor)
		for contour: Array in [OUTLINE, LEFT_FOLD, MID_FOLD, RIGHT_FOLD]:
			var points := PackedVector2Array(contour)
			draw_polyline(points, Color(0.0, 0.0, 0.0, 0.84), 5.0, true)
			draw_polyline(points, WHITE, 2.0, true)

func _ready() -> void:
	layer = 2
	_thought_row = Control.new()
	_thought_row.name = "ThoughtRow"
	_thought_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_thought_row.modulate.a = 0.0
	add_child(_thought_row)
	_thought = _label("ThoughtText", WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	_thought.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_thought.add_theme_constant_override("line_spacing", 5)
	_thought_row.add_child(_thought)
	_brain = BrainMark.new()
	_brain.name = "BrainMark"
	_brain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_thought_row.add_child(_brain)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.name = "ContextPrompt"
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_prompt_panel)
	_prompt_row = HBoxContainer.new()
	_prompt_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_prompt_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_child(_prompt_row)
	_prompt_key = _label("ContextKey", WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_prompt_row.add_child(_prompt_key)
	_prompt = _label("ContextAction", CAPTION, HORIZONTAL_ALIGNMENT_CENTER)
	_prompt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_prompt_row.add_child(_prompt)
	_prompt_panel.hide()
	_prompt_panel.resized.connect(_position_prompt)
	get_viewport().size_changed.connect(_layout)
	TlaProgress.comfort_changed.connect(_layout)
	TlaInput.touch_mode_changed.connect(func(_enabled: bool) -> void:
		var current := _prompt_text
		_prompt_text = ""
		_raw_thought = ""
		_thought.text = ""
		_layout()
		set_prompt(current))
	_layout()

func show_thought(text: String, active: bool, covered: bool, delta: float) -> void:
	if _raw_thought != text:
		_raw_thought = text
		_thought.text = TlaInput.prompt(text)
	_thought_row.modulate.a = move_toward(_thought_row.modulate.a, 1.0 if active else 0.0, delta * 3.6)
	set_covered(covered)

func set_prompt(text: String) -> void:
	if text == _prompt_text:
		return
	_prompt_text = text
	var has_key := text.begins_with("E  ")
	_prompt_key.text = ("互动" if TlaInput.touch_enabled() else "E") if has_key else ""
	_prompt_key.visible = has_key
	_prompt.text = TlaInput.prompt(text.substr(3) if has_key else text)
	_prompt_panel.visible = not text.is_empty() and not _covered
	_fit_prompt()

func set_covered(covered: bool) -> void:
	_covered = covered
	_thought_row.visible = not covered
	_prompt_panel.visible = not covered and not _prompt_text.is_empty()

func _layout() -> void:
	var vp := Vector2(get_viewport().size)
	var factor := clampf(minf(vp.x / 1280.0, vp.y / 720.0), 0.73, 2.1)
	var text_scale := factor * (1.22 if TlaProgress.larger_text else 1.0)
	var inset := roundf(26.0 * factor)
	var brain_size := Vector2(54.0, 52.0) * factor
	var gap := roundf(13.0 * factor)
	var text_width := minf(vp.x * 0.52, 560.0 * factor)
	if TlaInput.touch_enabled():
		text_width = minf(vp.x * 0.41, 575.0 * factor)
		inset = roundf(16 * factor)
	_thought_row.position = Vector2(vp.x - inset - brain_size.x - gap - text_width, inset)
	_thought_row.size = Vector2(text_width + gap + brain_size.x, brain_size.y)
	_thought.position = Vector2(0.0, roundf(11.0 * factor))
	_thought.size = Vector2(text_width, 0.0)
	_thought.add_theme_font_size_override("font_size", roundi(21.0 * text_scale))
	_thought.add_theme_constant_override("outline_size", roundi(5.0 * factor))
	_brain.position = Vector2(text_width + gap, 0.0)
	_brain.size = brain_size
	_brain.queue_redraw()

	var prompt_frame := StyleBoxFlat.new()
	prompt_frame.bg_color = Color(0.07, 0.07, 0.07, 0.94)
	prompt_frame.border_color = Color(0.36, 0.36, 0.36, 1.0)
	prompt_frame.set_border_width_all(1)
	prompt_frame.set_corner_radius_all(roundi(8.0 * factor))
	prompt_frame.content_margin_left = 10.0 * factor
	prompt_frame.content_margin_right = 14.0 * factor
	prompt_frame.content_margin_top = 6.0 * factor
	prompt_frame.content_margin_bottom = 6.0 * factor
	_prompt_panel.add_theme_stylebox_override("panel", prompt_frame)
	_prompt_row.add_theme_constant_override("separation", roundi(9.0 * factor))
	_prompt_key.custom_minimum_size = Vector2(24, 24) * factor
	_prompt_key.add_theme_font_size_override("font_size", roundi(18.0 * text_scale))
	_prompt.add_theme_font_size_override("font_size", roundi(18.0 * text_scale))
	_prompt.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING if TlaInput.touch_enabled() else TextServer.OVERRUN_TRIM_ELLIPSIS
	_fit_prompt()

func _fit_prompt() -> void:
	var font := _prompt.get_theme_font("font")
	var font_size := _prompt.get_theme_font_size("font_size")
	var text_width := font.get_string_size(_prompt.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var width: float = get_viewport().size.x * (0.31 if TlaInput.touch_enabled() else 0.58)
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if TlaInput.touch_enabled() and text_width > width else TextServer.AUTOWRAP_OFF
	_prompt.custom_minimum_size.x = minf(ceilf(text_width) + 1.0, width)
	_prompt_panel.reset_size()
	_position_prompt()

func _position_prompt() -> void:
	var vp := Vector2(get_viewport().size)
	var bottom := maxf(27.0, vp.y * 0.064)
	if TlaInput.touch_enabled():
		_prompt_panel.position = Vector2(vp.x * 0.468 - _prompt_panel.size.x * 0.5, vp.y * 0.965 - _prompt_panel.size.y)
		return
	_prompt_panel.position = Vector2((vp.x - _prompt_panel.size.x) * 0.5, vp.y - bottom - _prompt_panel.size.y)

func _label(node_name: String, color: Color, alignment: HorizontalAlignment) -> Label:
	var widget := Label.new()
	widget.name = node_name
	widget.mouse_filter = Control.MOUSE_FILTER_IGNORE
	widget.horizontal_alignment = alignment
	widget.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	widget.add_theme_font_override("font", TlaFont.cjk())
	widget.add_theme_color_override("font_color", color)
	widget.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.94))
	return widget
