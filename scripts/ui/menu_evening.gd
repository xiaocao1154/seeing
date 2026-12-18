extends Control

const Street := preload("res://scripts/ui/menu_street.gd")
const PIXEL := preload("res://fonts/pixel/fusion-pixel-12px-proportional-zh_hans.otf.woff2")
const PALETTE := {
	"#":0x080e1e, "h":0x14182b, "b":0x233253, "r":0x9f4938, "o":0xee7845, "a":0xffb658,
	"w":0xffedbc, "s":0xd9976b, "f":0xffcc8c, "m":0x82555a, "p":0xe9d6aa, "t":0xa8998a,
	"c":0x596887, "d":0x303955, "g":0x416073
}
const PERSON := [
	"        ######",
	"      ##########",
	"     #bdbhhhhh###",
	"    #bdhhhhhhhhh##",
	"    #bhhhhhhhh####",
	"   #bhhhhhhh##hs##",
	"    #hhhhhh#ssfaf#",
	"    #hhhh#ssff#ff#",
	"    ##hh#msffsfffw#",
	"     ###hssmsffsf#",
	"      #hh#mmssffw#",
	"       ##hmmssff#",
	"       #bmmsm###",
	"      #ooorrms#",
	"     #raaaaooor#",
	"    #ooooorrrroo#",
	"   #drr##ptpp#r#",
	"  #bb##htppppp##",
	"  ##h#htpppppwp#",
	" #cc#h#ttppppwp#",
	"#cbb##tttppppwp#",
	"#gbbb#tttpppptp#",
	"#bbbh#tttpppptp#",
	"#d##h#ttttppptp#",
	"##bdh#ttttpppwpp#",
	"#cbdh#tmtppppppp#",
	"#dbhh#tmttppppppp#",
	"#dbhh#ttmtttpppptp#",
	"#bbhh#tmtmttttpttp#",
	" #hhh#tmtmmmttttt##s#",
	"  ####tttttmmmtt#sfff#",
	"     #ttttpppppp##sf#",
	"     #tttppppppp# ##",
	"     #dttttttttd#",
	"      ##########"
]
const CAT := [
	" #    #",
	" #o##o#",
	" #aaaa#",
	"#awaoaa#",
	"#a#wa#o#",
	"#wwwwwr#",
	" #wwwor##",
	"  #wwaoao#",
	"  #wwaaaro#",
	"  #wpaaorro#",
	" #ww#woorrr#",
	" ##########"
]
var _street: ImageTexture
var _time := 0.0
var _pulse := 9.0
var _love := 0.0
var _next := 0.0
var _taps := 0
var _armed := false
var _window := 0.0
var _walker: ImageTexture
var _head: ImageTexture
var _cat: ImageTexture

func _sprite(rows:Array) -> ImageTexture:
	var bitmap := Image.create(24,rows.size(),false,Image.FORMAT_RGBA8)
	bitmap.fill(Color.TRANSPARENT)
	for y in rows.size():
		var row:String = rows[y]
		for x in row.length():
			if PALETTE.has(row[x]):
				bitmap.set_pixel(x,y,Color.hex((int(PALETTE[row[x]])<<8)|255))
	return ImageTexture.create_from_image(bitmap)

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_NEAREST
	_street = Street.new().bake()
	_head = _sprite(PERSON.slice(0,13))
	_walker = _sprite(PERSON.slice(13))
	_cat = _sprite(CAT)

func _process(delta:float) -> void:
	if not is_visible_in_tree():
		return
	_pulse += delta
	_love = maxf(0,_love-delta)
	_window = maxf(0,_window-delta)
	if TlaProgress.menu_motion:
		_time += delta
	elif not _armed:
		return
	_next -= delta
	if _next <= 0:
		_next = 1.0/24
		_armed = _love > 0 or _pulse < 1.1 or _window>0
		queue_redraw()

func wave() -> void:
	_window = 3.4
	_armed = true
	queue_redraw()

func tap() -> bool:
	_taps = _taps+1 if _pulse < 1.25 else 1
	_pulse = 0
	_armed = true
	var found := _taps == 3
	if found:
		_love = 2.5
		_taps = 0
	queue_redraw()
	return found

func _b(x:int,y:int,w:int,h:int,c:int,alpha:=1.0) -> void:
	var col := Color.hex((c<<8)|255)
	col.a = alpha
	draw_rect(Rect2(x,y,w,h),col)

func _stroke(x:int,y:int,u:int,v:int,c:int) -> void:
	var n := maxi(1,maxi(absi(u-x),absi(v-y)))
	for i in n+1:
		var t := float(i)/n
		_b(roundi(lerpf(x,u,t)), roundi(lerpf(y,v,t)),1,1,c)

func _draw() -> void:
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*4)
	draw_texture(_street,Vector2.ZERO)
	if _window > 0:
		var dx := 1 if TlaProgress.menu_motion and sin(_window*9)>0 else 0
		_b(303,14,5,6,0x6b3739)
		_b(302,15,7,3,0x6b3739)
		_b(302,20,7,5,0x71393c)
		_b(298,19,6,2,0x71393c)
		_b(298,16,2,4,0x71393c)
		_b(297+dx,14,2,3,0x71393c)
		_b(301,14,1,10,0x19192a)
	draw_string(PIXEL,Vector2(255,73),"早点回家" if _window>0 else "晚风商店",HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("653336"))
	for x in [307,310,313,316]:
		_b(x,65,2,7,0xbb5736)
	var t := _time if TlaProgress.menu_motion else 0.0
	if TlaProgress.menu_weather == 0:
		for i in 108:
			var y := fmod(i*53+t*(80+i%31),158)
			var x := fposmod(i*137-y*0.14,320)
			if x>114:
				_b(int(x),int(y),1,2+i%3,0xb2d7ff,0.12+i%4*0.032)
		for i in 12:
			var z := fmod(t*1.7+i*0.81,1)
			_b(150+i*14-int(z*4),138+(i*19)%21,1+int(z*7),1,0xa4beda,(1-z)*0.6)
	elif TlaProgress.menu_weather == 1:
		for i in 28:
			var x := 132+i*17%183+sin(i+t)*4
			var y := 71+i*41%72+sin(t*1.7+i*0.6)*3
			_b(roundi(x),roundi(y),1,1,0xffe994,0.55+sin(i+t*2)*0.4)
	for i in 9:
		var alpha := 0.55+0.4*sin(i*2.0+t*1.5)
		var x := 147+(i*47)%110
		var y := 6+(i*23)%47
		_b(x,y,1,1,0xffefd4,alpha)
		if alpha>0.84:
			_b(x-1,y,3,1,0xffefd4,0.4)
			_b(x,y-1,1,3,0xffefd4,0.4)
	# 脚、身体和杖的支点分离，停用动效时不晃。
	# 慢呼吸和身体换重心分开计时，鞋底和杖尖留在原地。
	var rise := 1 if sin(t*1.65)>0.37 else 0
	var lean := roundi(sin(t*0.91)*0.85)
	var listen := 1 if TlaProgress.menu_motion and (_window>0 or _love>0 or _pulse<0.52) else 0
	var nod := 1 if TlaProgress.menu_motion and (_love>0 or _pulse<0.38) else 0
	_b(194,142,46,1,0x17172a)
	_b(202,143,24,1,0x2b263b)
	for i in 19:
		var dx := floori(i*0.29)
		_b(214-dx,121+i,5,1,0x0b1123)
		_b(215-dx,121+i,1,1,0x283149)
		_b(219+dx,121+i,5,1,0x0c1326)
		_b(223+dx,121+i,1,1,0x523943)
	for x in [209,224]:
		_b(x,138,6,4,0x0a1020)
		_b(x+4,140,5,2,0x0a1020)
		_b(x+1,142,8,1,0xd6a47a)
		_b(x+4,139,2,1,0xd6a47a)
	var sy := 88-rise
	for i in 12:
		_b(216+lean-i,sy+15+roundi(i*0.4+sin(t*3-i*0.6)),1,3,0xc05a39)
	draw_texture(_walker,Vector2(208+lean,sy+13))
	var head_pos := Vector2i(208+lean+listen,sy+nod)
	draw_texture(_head,head_pos)
	if TlaProgress.menu_motion and fmod(t,5.8)>5.62:
		_b(head_pos.x+14,head_pos.y+7,1,1,0xffcc8c)
		_b(head_pos.x+14,head_pos.y+8,2,1,0x82555a)
	if _window>0:
		# 窗边的人也轻轻侧身。
		_b(302+roundi(sin(t*3)),19,5,3,0x71393c)
	var lift := roundi(maxf(0,1-_pulse*5)*4) if TlaProgress.menu_motion else 0
	var tip := 142-lift
	_stroke(228+lean,sy+30,232,sy+35,0x0b1021)
	_stroke(232,sy+35,246,tip-5,0xfff7d8)
	_stroke(246,tip-5,250,tip,0xff6539)
	_b(249,tip,3,1,0x090f25)
	if _pulse<0.88 and TlaProgress.menu_motion:
		for offset in [0.0,0.19]:
			var r:float = (_pulse-offset)*29
			if r>0:
				for i in 95:
					var a := i*TAU/95
					_b(250+roundi(cos(a)*r*1.6),142+roundi(sin(a)*r*0.31),1,1,0xffe9a7,clampf(1-r/23,0,1))
	var jump := roundi(maxf(0,sin(_love*PI))*3) if TlaProgress.menu_motion else 0
	for i in 10:
		var y := 140-roundi(i*i*0.068+sin(t*3.5+i*0.3)*i*0.24)-jump
		_b(275+i,y,2,2,0x873f30 if i%4<2 else 0xe79746)
	draw_texture(_cat,Vector2(266,131-jump))
	if _love>0:
		for i in 5:
			for j in 5:
				if ["01010","11111","11111","01110","00100"][i][j]=="1":
					_b(267+j,120+i-jump,1,1,0xff8051)
