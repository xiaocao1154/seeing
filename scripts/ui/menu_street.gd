extends RefCounted

# 以一个低分辨率画布分层绘制街口。只在菜单首次出现时烘一次，动态物件另画。
const W := 320
const H := 180
var img := Image.create(W,H,false,Image.FORMAT_RGB8)
var rng := RandomNumberGenerator.new()
const DARK := 0x0a1020
const NAVY := 0x111b33
const AMBER := 0xffcd78

func box(x:int,y:int,w:int,h:int,c:int) -> void:
	var r := Rect2i(x,y,w,h).intersection(Rect2i(0,0,W,H))
	if r.has_area():
		img.fill_rect(r,Color.hex((c << 8) | 255))

func line(x:int,y:int,u:int,v:int,c:int) -> void:
	var n := maxi(1,maxi(absi(u-x),absi(v-y)))
	for i in n+1:
		var t := float(i)/n
		box(roundi(lerpf(x,u,t)),roundi(lerpf(y,v,t)),1,1,c)

func oval(x:int,y:int,w:int,h:int,c:int) -> void:
	for j in range(-h,h+1):
		var dx := roundi(w*sqrt(1.0-pow(float(j)/(h+0.35),2.0)))
		box(x-dx,y+j,2*dx+1,1,c)

func glow(x:int,y:int,w:int,h:int,c:int,strength:float) -> void:
	var color := Color.hex((c << 8) | 255)
	for j in range(maxi(0,y-h),mini(H,y+h)):
		for i in range(maxi(0,x-w),mini(W,x+w)):
			var d := Vector2(float(i-x)/w,float(j-y)/h).length()
			if d < 1.0:
				img.set_pixel(i,j,img.get_pixel(i,j).lerp(color,strength*pow(1.0-d,2.0)))

func rand(a:int,b:int) -> int:
	return rng.randi_range(a,b)

func bake() -> ImageTexture:
	rng.seed = 1942
	var sky := Gradient.new()
	sky.offsets = PackedFloat32Array([0.0,0.38,0.73,1.0])
	sky.colors = PackedColorArray([Color("101633"),Color("354e83"),Color("a47f9d"),Color("ffc181")])
	for y in 111:
		img.fill_rect(Rect2i(0,y,W,1),sky.sample(float(y)/110))
	for i in 120:
		var x := rand(100,319)
		var y := rand(0,63)
		box(x,y,1,1,[0x5e78a2,0xb2c0d8,0x7c90b9][rand(0,2)])
	glow(213,21,35,35,0xffddae,0.45)
	oval(213,21,8,8,0xffefd1)
	oval(216,18,7,7,0x455683)
	for cloud in [[115,39,0x3b5080],[239,48,0x5d6291],[142,55,0x756995],[207,69,0x9f7b9e],[183,82,0xd99099]]:
		for i in 32:
			var x:int = cloud[0]+rand(-25,25)
			var y:int = cloud[1]-rand(0,6)
			box(x,y,rand(2,17),cloud[1]-y+1,cloud[2])
			box(x+7,cloud[1]+rand(1,4),rand(3,14),1,cloud[2])
	glow(191,97,70,32,0xffb785,0.64)
	for layer in 3:
		var x := 80
		while x < W:
			var w := rand(9,22)
			var y := rand(70,92)+layer*8
			if x < 173 or x > 230:
				y -= rand(3,19)
			var body:int = [0x615984,0x3a426c,0x202e51][layer]
			box(x,y,w,127-y,body)
			box(x+3,y-3,w-7,3,body)
			if rand(0,2)==0:
				box(x+5,y-9,1,9,body)
				box(x+5,y-10,1,1,0xff9277)
			for j in range(y+3,121,5):
				for i in range(x+2,x+w-1,4):
					if rand(0,4)<2:
						box(i,j,2,2,0xffc480 if rand(0,4)==0 else [0x89779a,0x68648a,0x384e76][layer])
			x += w+rand(0,3)
	# 远处居民楼与水塔、天线。
	for x in [116,144,240]:
		var y := 58 if x!=144 else 79
		box(x,y,26,128-y,0x172641)
		box(x+1,y-1,26,1,0x485173)
		box(x+6,y-6,8,6,0x202f50)
		line(x+19,y,x+19,y-13,0x121c37)
		box(x+15,y-10,9,1,0x121c37)
		for j in range(y+4,121,9):
			box(x,j+5,27,2,0x0f1b33)
			for i in range(x+2,x+22,7):
				box(i,j,5,4,0x364466 if rand(0,3) else 0xf9ad72)
				box(i+2,j,1,4,0x252e4b)
	box(79,119,200,15,0x384466)
	for i in 320:
		var x := rand(85,269)
		box(x,rand(119,132),rand(1,6),1,0x526183)
	# 斑驳的湿地面、积水与路缘。
	for j in range(133,H):
		var color := Color("374367").lerp(Color("080f22"),(j-133.0)/42.0)
		img.fill_rect(Rect2i(0,j,W,1),color)
	for i in 540:
		var x := rand(55,319)
		var y := rand(133,177)
		box(x,y,rand(1,7),1,[0x202b4b,0x172342,0x304064][rand(0,2)])
	for x in [174,194,208,248,280,292,308]:
		var w := 4 if x<270 else 10
		for y in range(133,168):
			if rand(0,42)>y-130:
				box(x+rand(-w,w),y,rand(1,w+1),1,[0x905f57,0x6b586b,0xdb9264,0x624a53][rand(0,3)])
	for x in range(50,420,32):
		line(x,133,x*2-221,165,0x151c34)
	box(0,150,W,1,0x58627b)
	box(0,151,W,3,0x131b30)
	box(0,154,W,1,0x374365)
	for i in range(50,320,7):
		box(i,145,6,1,0xc28d5e)
		box(i-1,147,6,1,0x966b54)
		box(i,146,6,1,0x554052)
	for i in range(80,340,20):
		line(i,151,i-1,153,0x060b1a)
	# 河岸栏杆。
	for x in range(88,254,10):
		box(x,120,2,14,NAVY)
		box(x,120,1,12,0x636078)
	for y in [120,127]:
		box(90,y,162,2,NAVY)
		box(90,y,162,1,0x736b7b)
	for x in [179,191,202,230]:
		box(x,114,1,6,NAVY)
		box(x-1,113,3,2,AMBER)
		glow(x,113,6,7,0xff9848,0.56)
	_wires()
	_store()
	_tree()
	_lamp()
	# 左侧树影向街景过渡，保留按钮和文字对比度。
	for x in W:
		var shade := 1.0-smoothstep(71.0,184.0,x)
		for y in H:
			var d := maxf(shade*0.99, smoothstep(149,177,y)*0.94)
			var tone := Color("080e1e").lerp(Color("101c31"),0.36*float(y)/H)
			img.set_pixel(x,y,img.get_pixel(x,y).lerp(tone,d))
	return ImageTexture.create_from_image(img)

func _wires() -> void:
	for data in [[104,-12,159,33,7],[159,33,310,-21,21],[159,39,309,0,15],[161,41,304,8,21],[160,48,253,45,9],[163,36,115,25,9]]:
		var n:int = absi(data[2]-data[0])
		for i in n+1:
			var t := float(i)/n
			var y := roundi(lerpf(data[1],data[3],t)+4*t*(1-t)*data[4])
			box(roundi(lerpf(data[0],data[2],t)),y,1,1,0x11182f)
	box(158,25,4,110,DARK)
	box(161,28,1,103,0x5d515e)
	for y in [32,39,47]:
		box(151,y,20,2,DARK)
		for x in [152,156,166,169]:
			box(x,y-3,1,3,DARK)
			box(x-1,y-3,3,1,0x1b233d)
	box(153,49,6,13,0x1a223a)
	box(153,49,6,1,0x4e5272)
	box(155,51,2,9,0x35425f)
	line(166,41,161,51,DARK)
	line(166,47,161,64,DARK)
	box(157,92,6,18,0x49435a)
	for x in range(233,249,5):
		box(x,123,3,10,0x151b2c)
		box(x,124,3,2,0xc18561)

func _store() -> void:
	# 二楼、外机、遮阳棚和店面。
	box(257,0,63,134,0x172138)
	box(253,0,4,132,0x10172d)
	box(259,0,2,115,0x634453)
	box(258,0,1,119,0x9a5e56)
	for x in [264,291]:
		box(x,4,23,31,0x0d1326)
		box(x+2,6,19,25,0x34405c)
		if x == 291:
			box(x+3,7,17,24,0xba6d4d)
			box(x+4,9,12,20,0xffbb68)
			box(x+6,10,9,18,0xffd486)
			box(x+4,7,4,23,0xd0865c)
		box(x+10,5,2,28,0x19192a)
		box(x+1,13,21,1,0x151a32)
		box(x-1,32,25,2,0x424466)
	for x in range(258,W,4):
		box(x,24,1,14,DARK)
	box(253,23,67,2,DARK)
	box(250,36,70,5,DARK)
	box(250,36,70,1,0x4f526b)
	box(284,44,24,12,0x3b3a4f)
	box(286,46,9,8,0x191e33)
	oval(290,50,3,3,0x53556c)
	for j in range(46,54,2):
		box(298,j,8,1,0x111931)
	box(248,59,72,73,0x3b2736)
	box(249,60,71,17,0xab5844)
	box(250,61,70,15,0xffbc64)
	box(250,62,70,13,0xffdd92)
	box(248,78,72,9,0x722e32)
	for x in range(246,321,7):
		var red := (x-246)%14==0
		for i in 8:
			box(x-floori(i*0.5),78+i,7,1,0xca5941 if red else 0xffb868)
		box(x-4,86,7,4,0x8a3735 if red else 0xe5884e)
		box(x-3,90,5,1,0x763035 if red else 0xc0784b)
	box(251,92,69,39,0xbc6444)
	for x in [254,277,300]:
		box(x,93,20,35,0xffb14e)
		box(x+1,94,18,29,0xffdc86)
		box(x+2,95,16,2,0xfff1ba)
		box(x+1,101,18,1,0x995043)
		box(x+3,98,1,27,0xffe8a0)
		if x != 277:
			for y in [111,120,127]:
				box(x,y,20,2,0x723944)
				for i in range(x+1,x+19,4):
					var h := rand(2,6)
					box(i,y-h,3,h,[0xe48a46,0xab5140,0x89604b,0x627171][rand(0,3)])
		else:
			box(x+9,93,2,36,0x914741)
			box(x+3,105,5,8,0xf79446)
			box(x+11,116,2,3,0x613643)
			box(x,128,20,2,0xffd478)
		box(x-2,92,2,39,0x62343a)
	box(249,131,71,3,0x402a39)
	box(250,132,70,1,0xf5a15b)
	box(276,134,24,2,0xd78952)
	for x in [248,312]:
		box(x,91,2,42,0x211d31)
		box(x,92,1,41,0x845145)
	glow(284,112,61,49,0xffaf45,0.24)
	for x in [244,251,305,316]:
		var y := rand(128,133)
		box(x-3,y,7,5,0x662e36)
		box(x-4,y-1,9,2,0xb85e40)
		for i in 17:
			oval(x+rand(-4,4),y-rand(2,9),1,1,[0x163038,0x324a42,0x647346][rand(0,2)])

func _tree() -> void:
	for i in range(11):
		line(117+i,138,118+i,28,DARK)
	for x in [138,149,176]:
		line(120,84,x,14,DARK)
		line(121,85,x+2,14,DARK)
	for i in 580:
		var x := rand(73,192)
		var y := rand(-9,67)
		if y < 7+pow((192.0-x)*0.10,2.0)+sin(x*0.32)*5:
			oval(x,y,rand(1,5),rand(1,3),[0x0a152b,0x152747,0x213658,0x112440,0x1e3550][rand(0,4)])
	for i in 230:
		oval(rand(90,157),rand(103,138),rand(1,6),rand(1,4),[0x0b1429,0x142539,0x213849,0x26394a][rand(0,3)])
	for i in 60:
		var x := rand(123,158)
		line(x,140,x+rand(-4,4),rand(128,139),0x0a1623)

func _lamp() -> void:
	box(184,70,3,66,0x11182a)
	box(186,70,1,65,0x88585a)
	box(183,125,5,11,0x13182b)
	line(185,70,191,64,DARK)
	line(186,70,192,64,DARK)
	box(191,64,12,2,DARK)
	box(195,65,10,3,0x11182c)
	box(196,68,8,2,0xffedb1)
	box(197,70,6,1,AMBER)
	glow(200,69,23,23,0xffac45,0.55)
	for y in range(71,145):
		var width := (y-70)*0.35
		for x in range(175,226):
			var a := clampf((width-absf(x-200)+2)*0.24,0.0,1.0)
			img.set_pixel(x,y,img.get_pixel(x,y).lerp(Color("ffd27f"),a*0.19))
	glow(198,139,35,7,0xffbb54,0.48)
	box(195,68,9,1,0xfff9ce)
