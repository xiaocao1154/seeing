extends Control

# 只读播放器进度，面板关闭后不再绘制。
var audio: MenuAudio
var _step := 0.0
const TYPE := preload("res://fonts/pixel/fusion-pixel-12px-proportional-zh_hans.otf.woff2")
const PAPER := Color("ffe0a1")
const INK := Color("0a1428")
const GOLD := Color("ffc473")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.y = 185
	texture_filter = TEXTURE_FILTER_NEAREST

func _process(delta:float) -> void:
	if not is_visible_in_tree():
		return
	_step -= delta
	if _step <= 0.0:
		_step = 0.08 if TlaProgress.menu_motion else 0.5
		queue_redraw()

func _box(x:float,y:float,w:float,h:float,c:Color) -> void:
	draw_rect(Rect2(x,y,w,h),c)

func _stamp(seconds:int) -> String:
	return "%02d:%02d" % [floori(seconds/60.0),seconds%60]

func _draw() -> void:
	if not is_instance_valid(audio) or not audio._amb.stream:
		return
	var data:Dictionary = MenuAudio.TRACKS[audio.track]
	var pos := audio._amb.get_playback_position()
	var length := audio._amb.stream.get_length()
	var paused := TlaProgress.menu_paused
	_box(0,0,size.x,size.y,Color("172945"))
	# 琥珀色磁带，两个转轮的相位来自实际播放位置。
	_box(24,32,198,122,INK)
	_box(28,28,190,122,GOLD)
	_box(24,33,198,112,GOLD)
	_box(34,39,178,83,PAPER)
	_box(34,55,178,6,Color("d5774c"))
	_box(34,63,178,5,Color("b45640"))
	_box(53,74,140,42,INK)
	_box(105,85,36,20,Color("526487"))
	for x in [76,170]:
		draw_circle(Vector2(x,95),16,PAPER)
		draw_circle(Vector2(x,95),10,INK)
		for i in 6:
			var phase := (pos*0.9 if TlaProgress.menu_motion else 0.0) + TAU*i/6
			_box(x-2+roundf(cos(phase)*10),93+roundf(sin(phase)*10),4,4,PAPER)
	for x in [33,207]:
		_box(x,134,5,5,INK)
	_box(71,132,104,18,Color("cc7648"))
	_box(81,138,84,12,INK)
	var left := 250
	var width := size.x-left-24
	var state := "已暂停" if paused else ("已静音" if TlaProgress.mix.music<=0 or TlaProgress.mix.master<=0 else "播放中")
	draw_string(TYPE,Vector2(left,43),data.title,HORIZONTAL_ALIGNMENT_LEFT,-1,36,PAPER)
	draw_string(TYPE,Vector2(size.x-105,40),state,HORIZONTAL_ALIGNMENT_LEFT,-1,24,GOLD)
	draw_string(TlaFont.cjk(),Vector2(left,79),data.name,HORIZONTAL_ALIGNMENT_LEFT,-1,23,Color.WHITE)
	draw_string(TlaFont.cjk(),Vector2(left,111),data.author,HORIZONTAL_ALIGNMENT_LEFT,-1,20,Color("b5cce6"))
	_box(left,130,width,5,Color("4d607e"))
	_box(left,130,maxf(3,width*pos/maxf(1,length)),5,GOLD)
	draw_string(TYPE,Vector2(left,165),_stamp(int(pos))+" / "+_stamp(int(length)),HORIZONTAL_ALIGNMENT_LEFT,-1,24,PAPER)
