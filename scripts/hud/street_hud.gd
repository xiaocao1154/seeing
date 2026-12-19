extends CanvasLayer

const UI := preload("res://scripts/ui/pixel_ui.gd")

const WHITE := UI.PAPER
const CAPTION := UI.PAPER

var _thought_row: Control
var _thought: Label
var _brain: BrainMark
var _prompt_panel: PanelContainer
var _prompt_row: HBoxContainer
var _prompt_key: Label
var _prompt: Label
var _prompt_text := ""
var _raw_thought := ""
var _covered := false

class BrainMark extends Control:
	const BRAIN := [
		"....###.###....",
		"..##..###..##..",
		".#..#..#..#..#.",
		".#..#..#..#..#.",
		"#..##..#..##..#",
		"#.#....##...#.#",
		"#.##...#...##.#",
		"#...#..#..#...#",
		".##...##....##.",
		"...###..####...",
		".....#..#......",
		".....###.......",
	]
	var phase := 0
	var pulse: Tween

	func echo() -> void:
		if pulse != null and pulse.is_valid():
			pulse.kill()
		phase = 0
		queue_redraw()
		if not TlaProgress.menu_motion:
			return
		pulse = create_tween()
		for frame in [1, 2, 3, 2, 1, 0]:
			pulse.tween_callback(func() -> void:
				phase = frame
				queue_redraw())
			pulse.tween_interval(0.085)

	func _draw() -> void:
		var u := maxi(2, roundi(size.x / 17))
		var at := ((size - Vector2(15,12) * u) / 2).round()
		UI.stamp(self, BRAIN, at + Vector2(0,u), u, UI.NIGHT)
		UI.stamp(self, BRAIN, at, u, UI.LAMP)
		for i in phase:
			draw_rect(Rect2(at + Vector2(9 + i*2, 12) * u, Vector2(u,u)), UI.LAMP)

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
		if not text.is_empty():
			_brain.echo()
	_thought_row.modulate.a = move_toward(_thought_row.modulate.a, 1.0 if active else 0.0, delta * 5.0 if TlaProgress.menu_motion else 1.0)
	set_covered(covered)

func set_prompt(text: String) -> void:
	if text == _prompt_text:
		return
	_prompt_text = text
	if not text.is_empty() and not _covered:
		UI.appear(_prompt_panel)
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
	var text_scale := UI.body(vp)
	var inset := roundf(26.0 * factor)
	var brain_size := Vector2(54.0, 52.0) * factor
	var gap := roundf(13.0 * factor)
	var text_width := roundf(minf(vp.x * 0.52, 560.0 * factor))
	if TlaInput.touch_enabled():
		text_width = minf(vp.x * 0.41, 575.0 * factor)
		inset = roundf(16 * factor)
	_thought_row.position = Vector2(vp.x - inset - brain_size.x - gap - text_width, inset)
	_thought_row.size = Vector2(text_width + gap + brain_size.x, brain_size.y)
	_thought.position = Vector2(0.0, roundf(11.0 * factor))
	_thought.size = Vector2(text_width, 0.0)
	_thought.add_theme_font_size_override("font_size", text_scale)
	_thought.add_theme_constant_override("outline_size", roundi(5.0 * factor))
	_brain.position = Vector2(text_width + gap, 0.0)
	_brain.size = brain_size
	_brain.queue_redraw()

	var prompt_frame := UI.box(UI.INK, UI.LINE, 10)
	prompt_frame.content_margin_top = 5.0
	prompt_frame.content_margin_bottom = 5.0
	_prompt_key.add_theme_stylebox_override("normal", UI.box(UI.LAMP, UI.LAMP, 6))
	_prompt_key.add_theme_color_override("font_color", UI.INK)
	_prompt_panel.add_theme_stylebox_override("panel", prompt_frame)
	_prompt_row.add_theme_constant_override("separation", roundi(9.0 * factor))
	_prompt_key.custom_minimum_size = Vector2(24, 24) * factor
	_prompt_key.add_theme_font_size_override("font_size", text_scale)
	_prompt.add_theme_font_size_override("font_size", text_scale)
	_prompt.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_fit_prompt()

func _fit_prompt() -> void:
	var font := _prompt.get_theme_font("font")
	var font_size := _prompt.get_theme_font_size("font_size")
	var text_width := font.get_string_size(_prompt.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var width: float = get_viewport().size.x * (0.31 if TlaInput.touch_enabled() else 0.58)
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if text_width > width else TextServer.AUTOWRAP_OFF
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
	widget.add_theme_font_override("font", UI.font())
	widget.add_theme_color_override("font_color", color)
	widget.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.94))
	return widget
