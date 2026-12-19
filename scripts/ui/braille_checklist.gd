extends CanvasLayer
class_name BrailleChecklist

const UI := preload("res://scripts/ui/pixel_ui.gd")

const MEMORY_HOLD := 100.0
const DISTRACTION_TIME := 4.0
const PANEL_SIZE := Vector2(224, 127)
const START_X := 37.0
const CELL_STEP := 34.0
const FIRST_ROW_Y := 39.0
const ROW_STEP := 48.0

# 按 GF 0019—2018 第 3、5～7、9～10 章校对。「豆腐」dòu fu，「叶菜」yècài。
# https://www.moe.gov.cn/jyb_sjzl/ziliao/A19/201807/W020180725666187054299.pdf
const ROWS := [
	[[1, 4, 5], [1, 2, 3, 5, 6], [1, 2, 4], [1, 3, 6]],
	[[1, 5], [2, 3], [1, 4], [2, 4, 6], [2, 3]],
]

var _memory_left := [0.0, 0.0]
var _read_cells := [0, 0]
var _distracted_left := 0.0
var _finger := Vector2.ZERO
var _mouse_reading := false
var _touch_index := -1
var _card: Control
var _hint: Label
var _shade: ColorRect
var _reading: Label

func _ready() -> void:
	layer = 8
	_shade = ColorRect.new()
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.color = UI.NIGHT
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card = Control.new()
	add_child(_card)
	_card.size = PANEL_SIZE
	_card.pivot_offset = PANEL_SIZE * 0.5
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.draw.connect(_draw_card)
	_hint = Label.new()
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_font_override("font", UI.font())
	_card.add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = 6.0
	_hint.offset_bottom = 30.0
	_reading = Label.new()
	_reading.add_theme_font_override("font", UI.font())
	_reading.add_theme_color_override("font_color", UI.LAMP)
	_hint.add_theme_color_override("font_color", UI.PAPER)
	_hint.add_theme_constant_override("outline_size", 3)
	_hint.add_theme_color_override("font_outline_color", UI.NIGHT)
	_reading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(_reading)
	_reading.position = Vector2(-45, -35)
	_reading.size = Vector2(PANEL_SIZE.x + 90, 28)
	get_viewport().size_changed.connect(_layout)
	TlaProgress.comfort_changed.connect(_layout)
	TlaInput.touch_mode_changed.connect(_layout.unbind(1))
	_layout()
	hide()

func _layout() -> void:
	cancel_reading()
	var touch := TlaInput.touch_enabled()
	_shade.visible = touch
	_reading.visible = touch
	var view := get_viewport().get_visible_rect().size
	var factor := minf(view.x * 0.56 / PANEL_SIZE.x, view.y * 0.42 / PANEL_SIZE.y) if touch else 1.0
	_card.scale = Vector2.ONE * factor
	_card.position = (view - PANEL_SIZE) * 0.5 if touch else Vector2((view.x - PANEL_SIZE.x) * 0.5, view.y - PANEL_SIZE.y - 112.0)
	_hint.text = "从左往右，逐行摸读" if touch else "左键按住滑过两行     右键收起"
	_hint.offset_left = -minf(140, (view.x / factor - PANEL_SIZE.x) * 0.48)
	_hint.offset_right = -_hint.offset_left
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for line in [_hint, _reading]:
		line.add_theme_font_size_override("font_size", roundi(UI.body(view) / factor))

func toggle_card() -> void:
	if visible:
		close_card()
		return
	_finger = Vector2(START_X - 17.0, FIRST_ROW_Y)
	_read_cells.fill(0)
	_reading.text = "随身清单"
	_card.queue_redraw()
	show()
	UI.appear(_card)
	UI.sound(self, "paper")

func close_card() -> void:
	if visible:
		UI.sound(self, "close")
	cancel_reading()
	hide()

func cancel_reading() -> void:
	_mouse_reading = false
	_touch_index = -1

func handle_read_input(event: InputEvent) -> void:
	if event.is_action("checklist_read"):
		_mouse_reading = event.is_pressed()
	elif event is InputEventMouseMotion:
		if _mouse_reading and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_move_finger(_finger + event.relative)
	elif event is InputEventScreenTouch:
		if event.pressed and not event.canceled and _touch_index < 0 and _card.get_global_rect().has_point(event.position):
			_touch_index = event.index
			_finger = _card.get_global_transform().affine_inverse() * event.position
			_move_finger(_finger)
		elif (not event.pressed or event.canceled) and event.index == _touch_index:
			_touch_index = -1
	elif event is InputEventScreenDrag and event.index == _touch_index:
		_move_finger(_card.get_global_transform().affine_inverse() * event.position)

func update_memory(delta: float) -> void:
	for i in range(_memory_left.size()):
		_memory_left[i] = maxf(0.0, _memory_left[i] - delta)
	_distracted_left = maxf(0.0, _distracted_left - delta)

func distract() -> void:
	if _memory_left[0] > 0.0 or _memory_left[1] > 0.0:
		_distracted_left = DISTRACTION_TIME

func remembered() -> String:
	if _distracted_left > 0.0:
		return "刚才一乱，清单有点记不清了。"
	if _memory_left[0] > 0.0 and _memory_left[1] > 0.0:
		return "清单：豆腐和一份叶菜。"
	if _memory_left[0] > 0.0:
		return "清单：豆腐。另一行还没想起来。"
	if _memory_left[1] > 0.0:
		return "清单：一份叶菜。另一行还没想起来。"
	return ""

func _move_finger(target: Vector2) -> void:
	target = target.clamp(Vector2.ZERO, PANEL_SIZE)
	var samples := maxi(1, ceili(_finger.distance_to(target) / 4.0))
	for step in range(1, samples + 1):
		_read_contact(_finger.lerp(target, float(step) / samples))
	_finger = target
	_card.queue_redraw()

func _read_contact(at: Vector2) -> void:
	for row in range(ROWS.size()):
		var next: int = _read_cells[row]
		if next == ROWS[row].size():
			continue
		var center := Vector2(START_X + CELL_STEP * next, FIRST_ROW_Y + ROW_STEP * row)
		var tolerance := 17.0 if _touch_index >= 0 else 11.0
		if absf(at.x - center.x) > 11.0 or absf(at.y - center.y) > tolerance:
			continue
		_read_cells[row] += 1
		if next == 0:
			TlaEvents.touch_read_started.emit()
		if _read_cells[row] == ROWS[row].size():
			_memory_left[row] = MEMORY_HOLD
			_distracted_left = 0.0
			_reading.text = remembered()

func _draw_card() -> void:
	var face := Rect2(Vector2.ZERO, _card.size)
	_card.draw_rect(face, UI.INK)
	_card.draw_rect(face, UI.LINE, false, 2.0)
	for row in range(ROWS.size()):
		for cell in range(ROWS[row].size()):
			var ink := UI.LAMP if cell < _read_cells[row] else UI.PAPER
			for value in ROWS[row][cell]:
				var dot := int(value) - 1
				var right := dot >= 3
				var y := float(posmod(dot, 3) - 1) * 7.0
				var center := Vector2(START_X + CELL_STEP * cell, FIRST_ROW_Y + ROW_STEP * row)
				_card.draw_circle(center + Vector2(4.0 if right else -4.0, y), 2.45, ink)
	_card.draw_arc(_finger, 11.0, 0.0, TAU, 24, UI.LAMP, 1.0, true)
