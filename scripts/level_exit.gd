extends Area3D
class_name LevelExit

# 关卡出口：不是"走到坐标 X"这种隐形判定，而是一眼能认出来的标识。
# 用户原话："过关点需要增加一点简单标识，有一点不一样。"
#
# 做法：金色门框 + 地面三道横线（通用"这里是出口"语法）+ 每关不同的中央符号。
# 符号不靠文字，靠形状区分章节，和游戏"不用 HUD 教学"的原则一致：
#   bars    三横线   1-1 基准出口
#   rings   双环     1-2 导声主题
#   triad   三竖条   1-3 序列主题
#   wave    波纹     1-4 水/空腔主题
#   diamond 菱形     1-5 静默主题
#   arrow   箭头     剧情关终点
#
# 标识常亮（不参与声呐显影）——这是唯一允许"不敲也看得见"的东西，
# 否则玩家根本找不到出口，正是 1-1 "过不了关"的直接原因之一。

@export var level_id: int = 1
@export var marker_style: StringName = &"bars"
@export var caption: String = "EXIT"
# 标识默认是 XY 平面的门框。关卡都沿 +X 前进，所以整体转 -90° 让正面朝向玩家。
# 不转的话从走廊看过去只有一根金色竖线——截图里就是这样。
@export var yaw_deg: float = -90.0
# 门未开前出口不生效。传门的 Node3D：门 visible=false 即视为已开。
@export var requires_unlock: Node3D = null
@export var show_marker: bool = true
var entry_allowed: Callable

var _marker: Node3D
var _fired: bool = false
var _tween: Tween
var _marker_player: Node3D

func _ready() -> void:
	add_to_group("level_exits")
	monitoring = true
	monitorable = false
	collision_layer = 0
	collision_mask = 1  # player
	_build_marker()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.0, 2.8, 1.4)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	add_child(cs)
	body_entered.connect(_on_body_entered)

func setup(p_level_id: int, p_style: StringName, p_caption: String, p_unlock: Node3D = null) -> void:
	level_id = p_level_id
	marker_style = p_style
	caption = p_caption
	requires_unlock = p_unlock
	if is_inside_tree():
		_build_marker()

func is_unlocked() -> bool:
	return requires_unlock == null or not requires_unlock.visible

func _build_marker() -> void:
	if _marker != null and is_instance_valid(_marker):
		_marker.hide()
		_marker.queue_free()
	if _tween != null:
		_tween.kill()
		_tween = null
	if not show_marker:
		set_process(false)
		return
	_marker = Node3D.new()
	_marker.name = "ExitMarker"
	_marker.rotation_degrees.y = yaw_deg
	add_child(_marker)

	var gold := TlaConfig.visual.exit_gold
	gold.a = TlaConfig.visual.exit_glow_intensity
	var street_exit := level_id >= 6 and level_id <= 9
	if street_exit:
		gold = Color(0.64, 0.64, 0.64, 0.28)
		_marker.hide()
	set_process(street_exit)

	# 门框：和旧版金框一致，但尺寸统一，玩家能学会"看到这个就是出口"
	var frame := MeshInstance3D.new()
	EdgeMeshFactory.apply_mesh(frame, EdgeMeshFactory.rect_edges(2.0, 2.8))
	frame.material_override = EdgeMeshFactory.line_material(gold)
	frame.position = Vector3(0.0, 1.5, 0.0)
	_marker.add_child(frame)

	# 地面三道横线：远看只有金框，走近低头才看到"脚下的出口线"，
	# 这就是用户要的"简单标识，有一点不一样"。
	var floor_lines := MeshInstance3D.new()
	var pts := PackedVector3Array()
	for i in range(3):
		var z := -0.42 + float(i) * 0.42
		pts.append(Vector3(-0.78, 0.0, z))
		pts.append(Vector3(0.78, 0.0, z))
	EdgeMeshFactory.apply_mesh(floor_lines, EdgeMeshFactory.segments(pts))
	floor_lines.material_override = EdgeMeshFactory.line_material(gold)
	floor_lines.position = Vector3(0.0, 0.06, 0.0)
	_marker.add_child(floor_lines)

	# 每关不同的中央符号，悬在门框中心偏上
	var symbol := MeshInstance3D.new()
	EdgeMeshFactory.apply_mesh(symbol, _symbol_mesh(marker_style))
	var sym_mat := EdgeMeshFactory.line_material(gold)
	symbol.material_override = sym_mat
	symbol.position = Vector3(0.0, 1.95, 0.0)
	_marker.add_child(symbol)

	# 极慢的呼吸：只动符号亮度，不闪、不转、不加大面积发光
	if street_exit:
		return
	_tween = create_tween().set_loops()
	_tween.tween_property(sym_mat, "albedo_color:a",
		TlaConfig.visual.exit_glow_intensity * 0.45, 1.1)
	_tween.tween_property(sym_mat, "albedo_color:a",
		TlaConfig.visual.exit_glow_intensity, 1.1)

func _process(_delta: float) -> void:
	if _marker == null:
		return
	if not is_instance_valid(_marker_player):
		_marker_player = get_tree().get_first_node_in_group("player") as Node3D
	_marker.visible = not TlaProgress.realism and is_instance_valid(_marker_player) \
		and _marker_player.global_position.distance_to(global_position) <= 2.4

func _symbol_mesh(style: StringName) -> ArrayMesh:
	match style:
		&"rings":
			var pts := PackedVector3Array()
			for r in [0.18, 0.32]:
				var seg := 18
				for i in range(seg):
					var a0 := TAU * float(i) / float(seg)
					var a1 := TAU * float(i + 1) / float(seg)
					pts.append(Vector3(cos(a0) * r, sin(a0) * r, 0.0))
					pts.append(Vector3(cos(a1) * r, sin(a1) * r, 0.0))
			return EdgeMeshFactory.segments(pts)
		&"triad":
			var pts := PackedVector3Array()
			for x in [-0.26, 0.0, 0.26]:
				pts.append(Vector3(x, -0.28, 0.0))
				pts.append(Vector3(x, 0.28, 0.0))
			return EdgeMeshFactory.segments(pts)
		&"wave":
			var pts := PackedVector3Array()
			for i in range(25):
				var x := -0.36 + float(i) * 0.03
				pts.append(Vector3(x, sin(float(i) * 0.62) * 0.13, 0.0))
			return EdgeMeshFactory.polyline(pts)
		&"diamond":
			var pts := PackedVector3Array([
				Vector3(0.0, 0.32, 0.0), Vector3(0.26, 0.0, 0.0),
				Vector3(0.0, -0.32, 0.0), Vector3(-0.26, 0.0, 0.0),
				Vector3(0.0, 0.32, 0.0),
			])
			return EdgeMeshFactory.polyline(pts)
		&"arrow":
			var pts := PackedVector3Array([
				Vector3(-0.30, 0.0, 0.0), Vector3(0.28, 0.0, 0.0),
				Vector3(0.08, 0.20, 0.0), Vector3(0.28, 0.0, 0.0),
				Vector3(0.08, -0.20, 0.0), Vector3(0.28, 0.0, 0.0),
			])
			return EdgeMeshFactory.polyline(pts)
		&"gap":
			# 断线：一条横线中间缺一段。盲道被截断的意思。
			var pts := PackedVector3Array()
			pts.append(Vector3(-0.32, 0.0, 0.0))
			pts.append(Vector3(-0.10, 0.0, 0.0))
			pts.append(Vector3(0.10, 0.0, 0.0))
			pts.append(Vector3(0.32, 0.0, 0.0))
			return EdgeMeshFactory.segments(pts)
		&"lane":
			# 车道：两条平行线 + 中间一段虚线
			var pts := PackedVector3Array()
			for y in [-0.18, 0.18]:
				pts.append(Vector3(-0.32, y, 0.0))
				pts.append(Vector3(0.32, y, 0.0))
			for i in range(3):
				var x := -0.24 + float(i) * 0.24
				pts.append(Vector3(x, 0.0, 0.0))
				pts.append(Vector3(x + 0.12, 0.0, 0.0))
			return EdgeMeshFactory.segments(pts)
		&"pane":
			# 玻璃：一个矩形，对角一道反光斜线
			var pts := PackedVector3Array([
				Vector3(-0.26, 0.30, 0.0), Vector3(0.26, 0.30, 0.0),
				Vector3(0.26, 0.30, 0.0), Vector3(0.26, -0.30, 0.0),
				Vector3(0.26, -0.30, 0.0), Vector3(-0.26, -0.30, 0.0),
				Vector3(-0.26, -0.30, 0.0), Vector3(-0.26, 0.30, 0.0),
				Vector3(-0.20, -0.20, 0.0), Vector3(0.14, 0.26, 0.0),
			])
			return EdgeMeshFactory.segments(pts)
		&"stair":
			# 楼梯：四级台阶剖面。站台这一关的出口在门洞后面。
			var pts := PackedVector3Array()
			var y := -0.26
			var x := -0.30
			for i in range(4):
				pts.append(Vector3(x, y, 0.0))
				pts.append(Vector3(x, y + 0.14, 0.0))
				pts.append(Vector3(x, y + 0.14, 0.0))
				pts.append(Vector3(x + 0.14, y + 0.14, 0.0))
				x += 0.14
				y += 0.14
			return EdgeMeshFactory.segments(pts)
		&"door":
			# 门：一个门框 + 门把手的小圆。找门牌这一关的出口。
			var pts := PackedVector3Array([
				Vector3(-0.24, 0.32, 0.0), Vector3(0.24, 0.32, 0.0),
				Vector3(0.24, 0.32, 0.0), Vector3(0.24, -0.32, 0.0),
				Vector3(0.24, -0.32, 0.0), Vector3(-0.24, -0.32, 0.0),
				Vector3(-0.24, -0.32, 0.0), Vector3(-0.24, 0.32, 0.0),
			])
			for i in range(10):
				var a0 := TAU * float(i) / 10.0
				var a1 := TAU * float(i + 1) / 10.0
				pts.append(Vector3(0.13 + cos(a0) * 0.045, -0.02 + sin(a0) * 0.045, 0.0))
				pts.append(Vector3(0.13 + cos(a1) * 0.045, -0.02 + sin(a1) * 0.045, 0.0))
			return EdgeMeshFactory.segments(pts)
		_:
			var pts := PackedVector3Array()
			for y in [-0.16, 0.0, 0.16]:
				pts.append(Vector3(-0.28, y, 0.0))
				pts.append(Vector3(0.28, y, 0.0))
			return EdgeMeshFactory.segments(pts)

func _on_body_entered(body: Node3D) -> void:
	if _fired or not body.is_in_group("player"):
		return
	if entry_allowed.is_valid() and not entry_allowed.call():
		return
	if not is_unlocked():
		TlaEvents.system_message.emit("门还锁着。", 12)
		return
	_fired = true
	TlaEvents.level_completed.emit(level_id, marker_style)

func _exit_tree() -> void:
	if _tween != null:
		_tween.kill()
		_tween = null
