extends RefCounted
class_name PropFactory

# 可辨识道具库。用户的原话是"更细致的建模，不然分辨不出来这是什么东西"。
# 白盒方块做不到这件事——玩家不敲时世界是黑的，敲一下只亮一个盒子，
# 他永远不知道那是什么。所以用**线框轮廓**画出具象物件：
# 摩托看得出两个轮子、车把、后视镜；牌子看得出立柱和牌面，敲亮后字也亮。
#
# 全部并入声呐显影：每个道具自带 RevealTarget，材质沿用 metal/wood，
# 敲上去的波纹、环密度、回波都跟现有系统一致，不改一行声呐代码。

static func _seg(pts: PackedVector3Array, a: Vector3, b: Vector3) -> void:
	pts.append(a)
	pts.append(b)

static func _box(pts: PackedVector3Array, c: Vector3, s: Vector3) -> void:
	var h := s * 0.5
	var p: Array[Vector3] = [
		c + Vector3(-h.x, -h.y, -h.z), c + Vector3(h.x, -h.y, -h.z),
		c + Vector3(h.x, -h.y, h.z), c + Vector3(-h.x, -h.y, h.z),
		c + Vector3(-h.x, h.y, -h.z), c + Vector3(h.x, h.y, -h.z),
		c + Vector3(h.x, h.y, h.z), c + Vector3(-h.x, h.y, h.z),
	]
	var edges: Array = [
		[0, 1], [1, 2], [2, 3], [3, 0],
		[4, 5], [5, 6], [6, 7], [7, 4],
		[0, 4], [1, 5], [2, 6], [3, 7],
	]
	for e in edges:
		_seg(pts, p[int(e[0])], p[int(e[1])])

static func _circle_xy(pts: PackedVector3Array, c: Vector3, r: float, seg: int = 16) -> void:
	for i in range(seg):
		var a0 := TAU * float(i) / float(seg)
		var a1 := TAU * float(i + 1) / float(seg)
		_seg(pts, c + Vector3(cos(a0) * r, sin(a0) * r, 0.0),
			c + Vector3(cos(a1) * r, sin(a1) * r, 0.0))

static func _circle_xz(pts: PackedVector3Array, c: Vector3, r: float, seg: int = 16) -> void:
	for i in range(seg):
		var a0 := TAU * float(i) / float(seg)
		var a1 := TAU * float(i + 1) / float(seg)
		_seg(pts, c + Vector3(cos(a0) * r, 0.0, sin(a0) * r),
			c + Vector3(cos(a1) * r, 0.0, sin(a1) * r))

# 统一的道具壳体：线框 + 暗色实体 + 碰撞 + RevealTarget。
static func _make_body(obj_name: String, pts: PackedVector3Array, bound: Vector3,
		material_id: StringName, requires_conduction: bool = false) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = obj_name
	body.set_meta("material_id", material_id)

	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = bound
	cs.shape = shape
	body.add_child(cs)

	var lines := MeshInstance3D.new()
	lines.name = "PropLines"
	EdgeMeshFactory.apply_mesh(lines, EdgeMeshFactory.segments(pts))
	lines.material_override = EdgeMeshFactory.line_material(TlaConfig.visual.wire_hidden)
	body.add_child(lines)

	# 道具**不要**实心盒。RevealTarget 会把实体从近黑提亮成暗青色，
	# 一个包住整辆摩托车的实体盒会直接把轮子和车把全盖掉——截图里就是一团方块。
	# 这里只留一个极小的核：RevealTarget 照常工作，但视觉上完全由线框说话。
	var solid := MeshInstance3D.new()
	solid.name = "PropCore"
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	EdgeMeshFactory.apply_mesh(solid, bm)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = TlaConfig.visual.dark_surface_color
	solid.material_override = sm
	solid.scale = Vector3(0.01, 0.01, 0.01)
	body.add_child(solid)

	var reveal := RevealTarget.new()
	reveal.name = "RevealTarget"
	body.add_child(reveal)
	reveal.setup(lines, solid, material_id, bound.length() * 0.5, bound,
		requires_conduction)
	return body

# 摩托车：两个轮子 + 车架三角 + 油箱 + 座垫 + 车把 + 后视镜 + 排气管。
# 车身沿 X 轴，玩家从 -X 方向过来时看到侧面，轮廓最清楚。
static func motorcycle(obj_name: String = "Motorcycle") -> StaticBody3D:
	var pts := PackedVector3Array()
	var rear := Vector3(-0.72, 0.36, 0.0)
	var front := Vector3(0.72, 0.36, 0.0)
	for c in [rear, front]:
		_circle_xy(pts, c, 0.34)
		# 辐条 8 根：4 根看起来像十字架，8 根才像轮子。
		# 敲亮的那 1.4 秒里，轮子能不能被认出来，全靠这几根线。
		for i in range(8):
			var a := TAU * float(i) / 8.0
			_seg(pts, c, c + Vector3(cos(a) * 0.30, sin(a) * 0.30, 0.0))
		_circle_xy(pts, c, 0.11, 8)
	# 车架主三角
	_seg(pts, rear, Vector3(-0.18, 0.80, 0.0))
	_seg(pts, Vector3(-0.18, 0.80, 0.0), front)
	_seg(pts, rear, Vector3(0.30, 0.74, 0.0))
	_seg(pts, Vector3(0.30, 0.74, 0.0), front)
	_seg(pts, Vector3(-0.18, 0.80, 0.0), Vector3(0.30, 0.74, 0.0))
	# 油箱 / 座垫
	_box(pts, Vector3(-0.06, 0.82, 0.0), Vector3(0.52, 0.24, 0.38))
	_box(pts, Vector3(0.44, 0.92, 0.0), Vector3(0.46, 0.10, 0.30))
	# 前叉 + 车把 + 两只后视镜（真实高度：车把 1.05、镜顶 1.15）
	_seg(pts, front, Vector3(0.60, 1.05, 0.0))
	_seg(pts, Vector3(0.60, 1.05, 0.0), Vector3(0.56, 1.05, 0.0))
	_seg(pts, Vector3(0.56, 1.05, -0.30), Vector3(0.56, 1.05, 0.30))
	for z in [-0.26, 0.26]:
		_seg(pts, Vector3(0.56, 1.05, z), Vector3(0.52, 1.15, z * 1.4))
		_circle_xy(pts, Vector3(0.51, 1.16, z * 1.4), 0.06, 10)
	# 排气 + 前灯
	_seg(pts, Vector3(-0.10, 0.46, 0.0), Vector3(-0.86, 0.40, 0.22))
	_circle_xy(pts, Vector3(0.62, 0.92, 0.0), 0.09, 10)
	# 链盘 + 后货架 + 脚踏：这三样是"这是一辆能骑的车"的关键细节。
	# 少一件，远处看就只剩两个圈加一根棍。
	_circle_xy(pts, Vector3(-0.30, 0.34, 0.10), 0.16, 12)
	_seg(pts, Vector3(-0.78, 0.72, 0.0), Vector3(-0.30, 0.76, 0.0))
	_seg(pts, Vector3(-0.78, 0.72, 0.0), Vector3(-0.80, 0.50, 0.0))
	_seg(pts, Vector3(0.06, 0.30, 0.0), Vector3(0.06, 0.30, 0.26))
	_seg(pts, Vector3(0.06, 0.30, -0.26), Vector3(0.06, 0.30, 0.0))
	return _make_body(obj_name, pts, Vector3(2.0, 1.28, 0.95), &"metal")

# 电动车：更矮、有脚踏板和车筐。剧情关的禁停牌指的就是它。
static func ebike(obj_name: String = "Ebike") -> StaticBody3D:
	var pts := PackedVector3Array()
	var rear := Vector3(-0.62, 0.30, 0.0)
	var front := Vector3(0.62, 0.30, 0.0)
	for c in [rear, front]:
		_circle_xy(pts, c, 0.28)
	_box(pts, Vector3(-0.05, 0.48, 0.0), Vector3(0.76, 0.18, 0.30))
	_box(pts, Vector3(0.36, 0.70, 0.0), Vector3(0.42, 0.09, 0.26))
	_seg(pts, rear, Vector3(-0.16, 0.62, 0.0))
	_seg(pts, Vector3(-0.16, 0.62, 0.0), front)
	_seg(pts, front, Vector3(0.52, 1.02, 0.0))
	_seg(pts, Vector3(0.52, 1.02, -0.28), Vector3(0.52, 1.02, 0.28))
	# 车筐
	_box(pts, Vector3(0.62, 1.04, 0.0), Vector3(0.34, 0.24, 0.36))
	# 脚踏
	_seg(pts, Vector3(-0.12, 0.28, 0.0), Vector3(-0.12, 0.28, 0.34))
	_circle_xy(pts, Vector3(-0.12, 0.28, 0.36), 0.09, 10)
	# 后视镜两只 + 前灯：电动车最好认的三件事就是车筐、后视镜、后座。
	for z in [-0.24, 0.24]:
		_seg(pts, Vector3(0.52, 1.02, z), Vector3(0.50, 1.14, z * 1.3))
		_circle_xy(pts, Vector3(0.49, 1.15, z * 1.3), 0.055, 8)
	_circle_xy(pts, Vector3(0.70, 0.86, 0.0), 0.08, 10)
	return _make_body(obj_name, pts, Vector3(1.8, 1.20, 0.90), &"metal")

# 禁停牌：两根立柱 + 牌面 + 真正的中文文字。
# 文字挂在 RevealTarget 上：没敲到时字是黑的，声波扫过才亮起来。
static func sign(obj_name: String, text: String, yaw_deg: float = -90.0) -> StaticBody3D:
	var pts := PackedVector3Array()
	_box(pts, Vector3(0.0, 1.85, 0.0), Vector3(2.0, 0.66, 0.08))
	_seg(pts, Vector3(-0.72, 1.52, 0.0), Vector3(-0.72, 0.0, 0.0))
	_seg(pts, Vector3(0.72, 1.52, 0.0), Vector3(0.72, 0.0, 0.0))
	_seg(pts, Vector3(-0.90, 0.04, 0.0), Vector3(0.90, 0.04, 0.0))
	var body := _make_body(obj_name, pts, Vector3(2.1, 2.2, 0.30), &"metal")

	var label := Label3D.new()
	label.name = "SignText"
	label.text = text
	label.pixel_size = 0.006
	label.font = TlaFont.cjk()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.rotation_degrees.y = yaw_deg
	label.position = Vector3(0.0, 1.85, 0.0)
	label.modulate = Color(1, 1, 1, 0.0)
	body.add_child(label)
	var reveal := body.get_node("RevealTarget") as RevealTarget
	if reveal != null:
		reveal.label_3d = label
	return body

# 盲道砖：横向砖缝 + 三排凸点。踩上去能走，不挡路。
#
# 几何按 body 原点居中建，再用 position.x 摆到 center_x。
# 旧写法把偏移塞进顶点、body 留在原点：视觉是对的，但碰撞盒整块偏到了原点，
# 于是"看不见的那块 6cm 台阶"和眼前这条盲道错开十几米——踩上去会莫名其妙高一截。
static func tactile_strip(obj_name: String, length: float, center_x: float = 0.0) -> StaticBody3D:
	var pts := PackedVector3Array()
	var x0 := -length * 0.5
	var x1 := length * 0.5
	_seg(pts, Vector3(x0, 0.0, -0.62), Vector3(x1, 0.0, -0.62))
	_seg(pts, Vector3(x0, 0.0, 0.62), Vector3(x1, 0.0, 0.62))
	var x := x0
	while x <= x1 + 0.01:
		_seg(pts, Vector3(x, 0.0, -0.62), Vector3(x, 0.0, 0.62))
		for z in [-0.34, 0.0, 0.34]:
			_seg(pts, Vector3(x - 0.06, 0.012, z), Vector3(x + 0.06, 0.012, z))
			_seg(pts, Vector3(x, 0.012, z - 0.06), Vector3(x, 0.012, z + 0.06))
		x += 0.5
	var body := _make_body(obj_name, pts, Vector3(length, 0.06, 1.24), &"wood")
	body.position.x = center_x
	return body

# 消防栓：圆柱身 + 两侧出水口 + 顶帽。
static func hydrant(obj_name: String = "Hydrant") -> StaticBody3D:
	var pts := PackedVector3Array()
	for y in [0.12, 0.85, 1.05]:
		_circle_xz(pts, Vector3(0.0, y, 0.0), 0.20, 12)
	for i in range(4):
		var a := TAU * float(i) / 4.0
		var x := cos(a) * 0.18
		var z := sin(a) * 0.18
		_seg(pts, Vector3(x, 0.12, z), Vector3(x, 1.05, z))
	_circle_xz(pts, Vector3(0.0, 1.16, 0.0), 0.24, 12)
	for z in [-0.28, 0.28]:
		_circle_xy(pts, Vector3(0.0, 0.62, z), 0.10, 10)
	return _make_body(obj_name, pts, Vector3(0.6, 1.3, 0.7), &"metal")

# 路障锥：三角轮廓 + 底座 + 两道反光条。
static func cone(obj_name: String = "Cone") -> StaticBody3D:
	var pts := PackedVector3Array()
	_box(pts, Vector3(0.0, 0.04, 0.0), Vector3(0.52, 0.08, 0.52))
	for z in [-0.18, 0.18]:
		_seg(pts, Vector3(-0.22, 0.08, z), Vector3(0.0, 0.82, z))
		_seg(pts, Vector3(0.0, 0.82, z), Vector3(0.22, 0.08, z))
	_seg(pts, Vector3(-0.22, 0.08, -0.18), Vector3(-0.22, 0.08, 0.18))
	_seg(pts, Vector3(0.22, 0.08, -0.18), Vector3(0.22, 0.08, 0.18))
	_seg(pts, Vector3(-0.14, 0.36, -0.13), Vector3(0.14, 0.36, 0.13))
	_seg(pts, Vector3(-0.09, 0.60, -0.08), Vector3(0.09, 0.60, 0.08))
	var body := _make_body(obj_name, pts, Vector3(0.55, 0.86, 0.55), &"wood")
	body.add_to_group("trippable")
	return body

# 垃圾桶：三层环 + 竖筋 + 盖。
static func bin(obj_name: String = "Bin") -> StaticBody3D:
	var pts := PackedVector3Array()
	for y in [0.05, 0.50, 0.95]:
		_circle_xz(pts, Vector3(0.0, y, 0.0), 0.28, 14)
	for i in range(6):
		var a := TAU * float(i) / 6.0
		var x := cos(a) * 0.27
		var z := sin(a) * 0.27
		_seg(pts, Vector3(x, 0.05, z), Vector3(x, 0.95, z))
	_circle_xz(pts, Vector3(0.0, 1.04, 0.0), 0.32, 14)
	_seg(pts, Vector3(-0.32, 1.04, 0.0), Vector3(0.32, 1.04, 0.0))
	return _make_body(obj_name, pts, Vector3(0.64, 1.1, 0.64), &"metal")

# 井盖（安全的）：圆 + 十字格纹。和"无盖井"形成对照，是致命物的教学。
static func manhole_cover(obj_name: String = "ManholeCover") -> StaticBody3D:
	var pts := PackedVector3Array()
	_circle_xz(pts, Vector3(0.0, 0.02, 0.0), 0.48, 20)
	_circle_xz(pts, Vector3(0.0, 0.02, 0.0), 0.34, 16)
	for i in range(4):
		var a := TAU * float(i) / 4.0
		var d := Vector3(cos(a) * 0.44, 0.02, sin(a) * 0.44)
		_seg(pts, d, -d)
	var body := _make_body(obj_name, pts, Vector3(1.0, 0.06, 1.0), &"metal")
	body.add_to_group("trippable")
	return body
