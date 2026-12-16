extends RefCounted
class_name StreetProps

# 街面道具库 —— 每一个都对应真实城市里挡住盲人的东西。
#
# 这里不设计"机关"。所有物件都来自可查证的现实困境：
#   · 共享单车堆 / 停在盲道上的汽车 / 快递纸箱 / 占道摊位  → 盲道被占用
#   · 行道树池 / 电线杆 / 隔离柱                            → 盲道被引到障碍上，或贴着障碍铺
#   · 没有警示条的玻璃门                                    → 声呐穿过去，人撞上去
#   · 无障碍坡道被车堵死                                    → 唯一能走的路被占用
#
# 用线框画具象轮廓，和 PropFactory 同一套语法：敲一下才看得见，看得见才认得出。

# ---------------------------------------------------------------- 基础变换

static func _transformed(src: PackedVector3Array, xf: Transform3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p in src:
		out.append(xf * p)
	return out

# ---------------------------------------------------------------- 共享单车

# 一辆共享单车：两个轮子 + 三角车架 + 车把 + 车筐 + 座垫。
# 尺寸按 26 寸车缩到 1.3m 长，和真实路面占比一致。
static func _bike_shape() -> PackedVector3Array:
	var pts := PackedVector3Array()
	var rear := Vector3(-0.55, 0.34, 0.0)
	var front := Vector3(0.55, 0.34, 0.0)
	for c in [rear, front]:
		PropFactory._circle_xy(pts, c, 0.32, 14)
		for i in range(4):
			var a := TAU * float(i) / 4.0
			PropFactory._seg(pts, c, c + Vector3(cos(a) * 0.28, sin(a) * 0.28, 0.0))
	# 车架三角
	PropFactory._seg(pts, rear, Vector3(-0.12, 0.72, 0.0))
	PropFactory._seg(pts, Vector3(-0.12, 0.72, 0.0), Vector3(0.32, 0.68, 0.0))
	PropFactory._seg(pts, Vector3(0.32, 0.68, 0.0), rear)
	PropFactory._seg(pts, Vector3(0.32, 0.68, 0.0), front)
	PropFactory._seg(pts, Vector3(-0.12, 0.72, 0.0), front)
	# 前叉 + 车把
	PropFactory._seg(pts, front, Vector3(0.52, 0.94, 0.0))
	PropFactory._seg(pts, Vector3(0.52, 0.94, -0.26), Vector3(0.52, 0.94, 0.26))
	# 座垫
	PropFactory._box(pts, Vector3(-0.22, 0.80, 0.0), Vector3(0.24, 0.06, 0.14))
	# 车筐（共享单车/买菜车都有）
	PropFactory._box(pts, Vector3(0.55, 0.80, 0.0), Vector3(0.22, 0.20, 0.26))
	return pts

# 共享单车堆：n 辆车倒伏交叠，横在盲道上。
# 现实中这是最典型的一种占用——不是"停"，是"倒"，倒成一片谁也搬不动。
static func shared_bike_pile(obj_name: String = "BikePile", count: int = 4) -> StaticBody3D:
	var pts := PackedVector3Array()
	var base := _bike_shape()
	var n: int = maxi(count, 1)
	var span: float = 1.8
	for i in range(n):
		var z: float = -span * 0.5 + span * float(i) / float(maxi(n - 1, 1))
		# 绕车长轴（X）转 80°：车从立着变成躺着，轮子贴地。
		var tilt := Basis(Vector3(1.0, 0.0, 0.0), deg_to_rad(80.0 + float(i % 3) * 6.0))
		var yaw := Basis(Vector3.UP, deg_to_rad(-14.0 + 10.0 * float(i)))
		var xf := Transform3D(yaw * tilt, Vector3(float(i % 2) * 0.22, 0.34, z))
		pts.append_array(_transformed(base, xf))
	return PropFactory._make_body(obj_name, pts, Vector3(1.9, 1.1, 2.3), &"metal")

# ---------------------------------------------------------------- 汽车

# 停在盲道上的汽车。车身沿 X，宽 1.78m，正好把盲道整个盖住。
#
# 尺寸对齐真实三厢轿车（4.4 × 1.78 × 1.42）。之前做到 1.55m 高，
# 站在旁边时车顶高过视线下缘，整辆车像一堵矮墙——比例一错，"人比车小"的感觉就来了。
static func parked_car(obj_name: String = "ParkedCar") -> StaticBody3D:
	var pts := PackedVector3Array()
	# 车身（下沿离地 0.22，上沿 0.86）
	PropFactory._box(pts, Vector3(0.0, 0.54, 0.0), Vector3(4.24, 0.64, 1.78))
	# 车顶（0.84..1.42）
	PropFactory._box(pts, Vector3(-0.12, 1.13, 0.0), Vector3(2.24, 0.58, 1.62))
	# 引擎盖与后备箱：两道台阶线，让侧面轮廓成"车"而不是"砖"
	PropFactory._seg(pts, Vector3(1.10, 0.86, -0.89), Vector3(1.10, 0.86, 0.89))
	PropFactory._seg(pts, Vector3(-1.24, 0.86, -0.89), Vector3(-1.24, 0.86, 0.89))
	# 四轮（带辐条）+ 前后灯 + 车窗分隔 + 后视镜 + 车牌框
	for x in [-1.36, 1.36]:
		for z in [-0.86, 0.86]:
			var c := Vector3(x, 0.30, z)
			PropFactory._circle_xy(pts, c, 0.30, 14)
			for i in range(6):
				var a := TAU * float(i) / 6.0
				PropFactory._seg(pts, c, c + Vector3(cos(a) * 0.25, sin(a) * 0.25, 0.0))
			PropFactory._circle_xy(pts, c, 0.09, 8)
	# 车窗：A/B 柱与腰线
	PropFactory._seg(pts, Vector3(1.00, 0.86, -0.82), Vector3(1.00, 1.42, -0.72))
	PropFactory._seg(pts, Vector3(1.00, 0.86, 0.82), Vector3(1.00, 1.42, 0.72))
	PropFactory._seg(pts, Vector3(-1.16, 0.86, -0.82), Vector3(-1.16, 1.42, -0.72))
	PropFactory._seg(pts, Vector3(-1.16, 0.86, 0.82), Vector3(-1.16, 1.42, 0.72))
	PropFactory._seg(pts, Vector3(-0.12, 0.86, -0.90), Vector3(-0.12, 0.86, 0.90))
	# 前后灯
	PropFactory._circle_xy(pts, Vector3(2.10, 0.60, -0.60), 0.12, 10)
	PropFactory._circle_xy(pts, Vector3(2.10, 0.60, 0.60), 0.12, 10)
	# 车牌框 + 保险杠
	PropFactory._box(pts, Vector3(2.13, 0.38, 0.0), Vector3(0.04, 0.18, 0.58))
	PropFactory._seg(pts, Vector3(2.10, 0.28, -0.86), Vector3(2.10, 0.28, 0.86))
	PropFactory._seg(pts, Vector3(-2.10, 0.28, -0.86), Vector3(-2.10, 0.28, 0.86))
	# 后视镜
	for z in [-0.96, 0.96]:
		PropFactory._seg(pts, Vector3(0.86, 0.94, z * 0.82), Vector3(0.86, 0.92, z))
		PropFactory._box(pts, Vector3(0.84, 0.90, z * 1.00), Vector3(0.09, 0.13, 0.19))
	return PropFactory._make_body(obj_name, pts, Vector3(4.30, 1.45, 1.92), &"metal")

# ---------------------------------------------------------------- 快递箱

# 快递纸箱堆：箱子尺寸不一、互相错位。木材质，敲起来闷。
static func parcel_stack(obj_name: String = "ParcelStack") -> StaticBody3D:
	var pts := PackedVector3Array()
	var sizes: Array[Vector3] = [
		Vector3(0.62, 0.46, 0.52), Vector3(0.54, 0.40, 0.48),
		Vector3(0.70, 0.34, 0.44), Vector3(0.46, 0.36, 0.42),
		Vector3(0.58, 0.30, 0.40),
	]
	var heights: Array[float] = [0.0, 0.0, 0.46, 0.46, 0.86]
	for i in range(sizes.size()):
		var s: Vector3 = sizes[i]
		var x: float = -0.55 + 0.55 * float(i % 3) + 0.06 * float(i)
		var z: float = -0.55 + 0.55 * float(i % 2) + 0.10 * float(i % 3)
		PropFactory._box(pts, Vector3(x, heights[i] + s.y * 0.5, z), s)
	return PropFactory._make_body(obj_name, pts, Vector3(1.5, 1.1, 1.3), &"wood")

# ---------------------------------------------------------------- 占道摊位

# 路边摊：一张桌子 + 遮阳伞 + 两个货箱。伞是这条街最容易被敲出来的东西。
static func street_stall(obj_name: String = "StreetStall") -> StaticBody3D:
	var pts := PackedVector3Array()
	# 桌面 + 四条腿
	PropFactory._box(pts, Vector3(0.0, 0.74, 0.0), Vector3(1.80, 0.08, 0.80))
	for x in [-0.80, 0.80]:
		for z in [-0.34, 0.34]:
			PropFactory._seg(pts, Vector3(x, 0.70, z), Vector3(x, 0.0, z))
	# 桌面货物
	PropFactory._box(pts, Vector3(-0.45, 0.88, 0.0), Vector3(0.50, 0.20, 0.44))
	PropFactory._box(pts, Vector3(0.30, 0.90, 0.0), Vector3(0.44, 0.24, 0.40))
	# 遮阳伞：中柱 + 八边伞面
	PropFactory._seg(pts, Vector3(0.0, 0.78, 0.0), Vector3(0.0, 2.16, 0.0))
	for i in range(8):
		var a0 := TAU * float(i) / 8.0
		var a1 := TAU * float(i + 1) / 8.0
		PropFactory._seg(pts,
			Vector3(cos(a0) * 1.15, 2.02, sin(a0) * 1.15),
			Vector3(cos(a1) * 1.15, 2.02, sin(a1) * 1.15))
		PropFactory._seg(pts, Vector3(0.0, 2.20, 0.0),
			Vector3(cos(a0) * 1.15, 2.02, sin(a0) * 1.15))
	# 桌下货箱
	PropFactory._box(pts, Vector3(0.55, 0.18, 0.50), Vector3(0.48, 0.36, 0.40))
	return PropFactory._make_body(obj_name, pts, Vector3(2.4, 2.25, 2.4), &"wood")

# ---------------------------------------------------------------- 行道树

# 行道树：树干 + 树池方框。树池是真实的高频崴脚点——
# 铁篦子缺失、树池下沉、或者干脆只有一圈凸起的砖。
static func roadside_tree(obj_name: String = "Tree") -> StaticBody3D:
	var pts := PackedVector3Array()
	# 树干
	for y in [0.05, 1.10, 2.10]:
		PropFactory._circle_xz(pts, Vector3(0.0, y, 0.0), 0.15, 10)
	PropFactory._seg(pts, Vector3(0.0, 0.05, 0.15), Vector3(0.0, 2.10, 0.15))
	PropFactory._seg(pts, Vector3(0.0, 0.05, -0.15), Vector3(0.0, 2.10, -0.15))
	PropFactory._seg(pts, Vector3(0.15, 0.05, 0.0), Vector3(0.15, 2.10, 0.0))
	PropFactory._seg(pts, Vector3(-0.15, 0.05, 0.0), Vector3(-0.15, 2.10, 0.0))
	# 两根主枝
	PropFactory._seg(pts, Vector3(0.0, 2.10, 0.0), Vector3(0.52, 2.72, 0.20))
	PropFactory._seg(pts, Vector3(0.0, 2.10, 0.0), Vector3(-0.46, 2.66, -0.24))
	# 树池：一圈方框（0.7m 见方，高 0.12），踩进去就是崴脚
	var h := 0.62
	for sx in [-h, h]:
		PropFactory._seg(pts, Vector3(sx, 0.12, -h), Vector3(sx, 0.12, h))
	for sz in [-h, h]:
		PropFactory._seg(pts, Vector3(-h, 0.12, sz), Vector3(h, 0.12, sz))
		PropFactory._seg(pts, Vector3(-h, 0.0, sz), Vector3(-h, 0.12, sz))
	var body := PropFactory._make_body(obj_name, pts, Vector3(1.35, 2.75, 1.35), &"wood")
	body.add_to_group("trippable")
	return body

# ---------------------------------------------------------------- 电线杆

# 电线杆：杆身 + 顶部横担 + 一根斜拉线。
# 拉线是最阴的——它从杆顶斜到地面，敲地时几乎扫不到，走过去正好勒到脖颈。
static func utility_pole(obj_name: String = "UtilityPole") -> StaticBody3D:
	var pts := PackedVector3Array()
	for y in [0.05, 1.60, 3.20]:
		PropFactory._circle_xz(pts, Vector3(0.0, y, 0.0), 0.18, 12)
	for i in range(4):
		var a := TAU * float(i) / 4.0
		PropFactory._seg(pts,
			Vector3(cos(a) * 0.18, 0.05, sin(a) * 0.18),
			Vector3(cos(a) * 0.18, 3.20, sin(a) * 0.18))
	# 横担
	PropFactory._seg(pts, Vector3(-0.75, 3.05, 0.0), Vector3(0.75, 3.05, 0.0))
	PropFactory._seg(pts, Vector3(-0.55, 2.75, 0.0), Vector3(0.55, 2.75, 0.0))
	# 斜拉线：从 2.9m 高斜插到 1.6m 外的地面
	PropFactory._seg(pts, Vector3(0.0, 2.90, 0.0), Vector3(1.55, 0.05, 0.0))
	return PropFactory._make_body(obj_name, pts, Vector3(0.6, 3.25, 0.6), &"metal")

# ---------------------------------------------------------------- 隔离柱

# 隔离柱一排：商场门口常见。矮、硬、贴着盲道铺，盲杖扫不到顶部。
# 每根柱子是**独立的碰撞体**——整排合成一个碰撞盒的话，玩家就从柱子中间穿不过去了，
# 而现实中这一排柱子本来就是"拦车不拦人"的。
static func bollard_row(obj_name: String, count: int, spacing: float) -> Node3D:
	var root := Node3D.new()
	root.name = obj_name
	var n: int = maxi(count, 1)
	for i in range(n):
		var z: float = (float(i) - float(n - 1) * 0.5) * spacing
		var pts := PackedVector3Array()
		for y in [0.03, 0.72]:
			PropFactory._circle_xz(pts, Vector3(0.0, y, 0.0), 0.11, 12)
		PropFactory._seg(pts, Vector3(0.11, 0.03, 0.0), Vector3(0.11, 0.72, 0.0))
		PropFactory._seg(pts, Vector3(-0.11, 0.03, 0.0), Vector3(-0.11, 0.72, 0.0))
		PropFactory._seg(pts, Vector3(0.0, 0.03, 0.11), Vector3(0.0, 0.72, 0.11))
		PropFactory._seg(pts, Vector3(0.0, 0.03, -0.11), Vector3(0.0, 0.72, -0.11))
		var body := PropFactory._make_body("%s_%d" % [obj_name, i], pts,
			Vector3(0.28, 0.76, 0.28), &"metal")
		root.add_child(body)
		body.position = Vector3(0.0, 0.0, z)
		# 隔离柱是绊倒的重灾区：矮、硬、间距刚好卡在杖的扫掠之外。
		body.add_to_group("trippable")
	return root

# ---------------------------------------------------------------- 斑马线

# 斑马线：常亮但很暗。它是这条街上唯一"看得见"的路线提示，
# 和盲道同一个语法——城市用白漆告诉看得见的人往哪走。
#
# 几何要点：白条的长轴要**顺着车流方向**（沿 Z），沿人行横穿方向（X）一条条排开。
# 反过来画就成了车道分道线——第一版就是这么错的，截图里满屏扇形线。
static func crosswalk(obj_name: String, length_x: float, width_z: float,
		bar_gap: float = 0.9) -> MeshInstance3D:
	var pts := PackedVector3Array()
	var half_x := length_x * 0.5
	var half_z := width_z * 0.5
	var x := -half_x
	while x <= half_x:
		pts.append(Vector3(x, 0.02, -half_z))
		pts.append(Vector3(x, 0.02, half_z))
		x += bar_gap
	var mi := MeshInstance3D.new()
	mi.name = obj_name
	EdgeMeshFactory.apply_mesh(mi, EdgeMeshFactory.segments(pts))
	var col := TlaConfig.visual.wire_hidden.lerp(TlaConfig.visual.wire_lit, 0.46)
	mi.material_override = EdgeMeshFactory.line_material(col)
	return mi

# ---------------------------------------------------------------- 盲道（常亮）

# 常亮的盲道砖。全工程只有两样东西不依赖声呐：出口标识、盲道。
# 理由一致——它们本来就是给人"顺着走"的，藏起来就没意义了。
static func tactile_strip_lit(obj_name: String, length: float, center_x: float,
		brightness: float = 0.45) -> StaticBody3D:
	var body := PropFactory.tactile_strip(obj_name, length, center_x)
	var reveal := body.get_node_or_null("RevealTarget")
	if reveal != null:
		body.remove_child(reveal)
		reveal.queue_free()
	var lines := body.get_node_or_null("PropLines") as MeshInstance3D
	if lines != null:
		var mat := lines.material_override as StandardMaterial3D
		if mat != null:
			mat.albedo_color = TlaConfig.visual.wire_hidden.lerp(
				TlaConfig.visual.wire_lit, brightness)
	# 抬高 2cm：砖缝线原本和地板顶面完全共面，重敲把地板点亮之后，
	# 深度值相等，地板会把盲道整条吃掉——表现就是"走到近处盲道突然消失了"。
	body.position.y = 0.02
	body.add_to_group("story_blind_path")
	return body

# ---------------------------------------------------------------- 告知牌

# 单立柱告知牌。和 PropFactory.sign 的区别：窄、单柱，能立在通道边缘不挡路，
# 牌面固定朝 -X（玩家前进方向），文字跟着牌面一起亮。
static func notice_board(obj_name: String, text: String, width: float = 1.8) -> StaticBody3D:
	var pts := PackedVector3Array()
	PropFactory._box(pts, Vector3(0.0, 1.52, 0.0), Vector3(width, 0.60, 0.07))
	PropFactory._seg(pts, Vector3(0.0, 1.22, 0.0), Vector3(0.0, 0.0, 0.0))
	PropFactory._seg(pts, Vector3(-0.24, 0.03, 0.0), Vector3(0.24, 0.03, 0.0))
	var body := PropFactory._make_body(obj_name, pts, Vector3(width + 0.1, 1.9, 0.16), &"metal")

	var label := Label3D.new()
	label.name = "SignText"
	label.text = text
	# Label3D 不设 font_size 时是 32px，一个汉字约 32px 宽。
	# 11 个字 × 32px × 0.0056 ≈ 1.97m，正好铺满 1.8–2.0m 的牌面。
	# 之前把 font_size 抬到 48 又沿用 0.006，字直接冲出牌面一大截。
	label.pixel_size = 0.0056 * (width / 2.0)
	label.font = TlaFont.cjk()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.rotation_degrees.y = -180.0
	label.position = Vector3(0.0, 1.52, 0.0)
	label.modulate = Color(1, 1, 1, 0.0)
	body.add_child(label)
	var reveal := body.get_node("RevealTarget") as RevealTarget
	if reveal != null:
		reveal.label_3d = label
	return body
