extends Button

# 菜单图标与对齐标记使用同一套点阵。
const MARKS := [
	["0100000","0111000","0111110","0111111","0111110","0111000","0100000"],
	["0011100","0100010","1001001","1001101","1000001","0100010","0011100"],
	["0011100","1101011","1011101","1110111","1011101","1101011","0011100"],
	["0000000","1110111","1001001","1011101","1001001","1001001","1110111"],
	["1100000","1111101","1111111","1111111","1000111","1000000","1000000"],
	["1111110","1000010","1011010","1000010","1011010","1000010","1111110"],
	["1111000","1000010","1000001","1011111","1000001","1000010","1111000"]
]
const GOLD := Color("ffd184")
const PAPER := Color("fff1d4")
const INK := Color("131c34")
var slot := 0
var _phase := 0.0
var _frame := 0

func _ready() -> void:
	focus_entered.connect(_select)
	focus_exited.connect(_refresh)
	set_process(false)

func _select() -> void:
	_phase = 0
	_refresh()

func _refresh() -> void:
	set_process(has_focus() and TlaProgress.menu_motion)
	queue_redraw()

func _process(delta:float) -> void:
	_phase += delta
	if int(_phase*12) != _frame:
		_frame = int(_phase*12)
		queue_redraw()

func _draw() -> void:
	var selected := has_focus() and not disabled
	var ink := INK if selected else (PAPER if TlaProgress.menu_contrast else Color("d0dded"))
	var u := 4 if size.y >= 62 else 3
	var pos := Vector2(25 + (roundi(6*maxf(0,1-_phase*6)) if selected and TlaProgress.menu_motion else 0),roundf((size.y-7*u)*0.5))
	for y in 7:
		for x in 7:
			if MARKS[slot][y][x] == "1":
				draw_rect(Rect2(pos+Vector2(x,y)*u,Vector2.ONE*u),ink)
	if not selected:
		return
	var t := _phase if TlaProgress.menu_motion else 0.0
	var edge := PAPER if TlaProgress.menu_contrast else GOLD
	for i in 3:
		for left in [true,false]:
			draw_rect(Rect2(-9+i*3 if left else size.x+i*3, 9-i*3 if left else 3+i*3, 3, size.y-(18-i*6 if left else 6+i*6)),edge)
	for i in 9:
		var h := 2+roundi((1.0-absf(i-4)/6.0)*(7+6*sin(t*6+i*2.2)))
		draw_rect(Rect2(size.x-62+5*i,roundf(size.y/2)-h,3,h*2),INK)
