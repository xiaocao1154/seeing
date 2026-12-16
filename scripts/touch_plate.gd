extends StaticBody3D
class_name TouchPlate

# 触摸读识牌 —— 盲文 / 凸字标识。
#
# 现实依据：公共场所的楼层号、出口编号、"设备间 非工作人员勿入"这类标识，
# 规范上应当配盲文或凸字。做得好的地方真有；做不好的地方，牌子挂在那儿，
# 对看不见的人来说就是一块铁皮。
#
# 这一条和声呐是两套感官，玩法上也必须分开：
#   · 声呐是"远远地知道有个东西" —— 敲一下，板子亮起来，看得见轮廓。
#   · 触摸是"走近了才知道它写什么" —— 必须站到 1.6m 内按 E。
#   · 摸读时人是站住的、手是占着的 —— 这正是盲人在公共场所里最被动的几秒。
#
# 所以这一关的核心不是"能不能摸到"，而是"你要不要停下来摸"。
# 只靠敲、不摸，就只能猜哪个楼梯对；猜错就是一段死路。

@export var read_text: String = ""
@export var read_range: float = 1.6
@export var plate_width: float = 0.64
@export var plate_height: float = 0.44
var managed_interaction: bool = false

var _label: Label3D
var _reveal: RevealTarget
var _lines: MeshInstance3D
var _hinted: bool = false
var _read: bool = false
var _player: Node3D

func setup(text: String, width: float = 0.64) -> void:
	read_text = text
	plate_width = width

func _ready() -> void:
	add_to_group("touch_plates")
	_build()
	if managed_interaction:
		set_process(false)
	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty():
		_player = players[0] as Node3D

func _build() -> void:
	var h := plate_height
	var w := plate_width
	var pts := PackedVector3Array()
	# 板体
	PropFactory._box(pts, Vector3.ZERO, Vector3(0.07, h, w))
	# 盲文点阵：2 列 × 3 行，凸出 1.5cm。这是"摸得出来"的部分。
	var dot_y := [h * 0.28, 0.0, -h * 0.28]
	for i in range(3):
		for sx in [-0.045, 0.045]:
			var y: float = dot_y[i]
			PropFactory._circle_xy(pts, Vector3(sx, y, -0.10), 0.028, 8)
			PropFactory._circle_xy(pts, Vector3(sx, y, 0.10), 0.028, 8)

	_lines = MeshInstance3D.new()
	_lines.name = "PlateLines"
	EdgeMeshFactory.apply_mesh(_lines, EdgeMeshFactory.segments(pts))
	# 常亮，但极暗：它得"存在"，不该"发光"。发光的是声呐，不是牌子。
	_lines.material_override = EdgeMeshFactory.line_material(
		TlaConfig.visual.wire_hidden.lerp(TlaConfig.visual.wire_lit, 0.22))
	add_child(_lines)

	var solid := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	EdgeMeshFactory.apply_mesh(solid, bm)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = TlaConfig.visual.dark_surface_color
	solid.material_override = sm
	solid.scale = Vector3(0.01, 0.01, 0.01)
	add_child(solid)

	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.09, h, w)
	cs.shape = shape
	add_child(cs)

	_reveal = RevealTarget.new()
	_reveal.name = "RevealTarget"
	add_child(_reveal)
	_reveal.setup(_lines, solid, &"metal", 0.4, Vector3(0.09, h, w))

	# 板面上的字：只有摸读过才亮。不摸，它就不存在。
	_label = Label3D.new()
	_label.name = "PlateText"
	_label.text = read_text
	_label.pixel_size = 0.0022
	_label.font = TlaFont.cjk()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.rotation_degrees.y = -90.0
	_label.position = Vector3(-0.05, 0.0, 0.0)
	_label.modulate = Color(0.72, 0.88, 0.92, 0.0)
	add_child(_label)

func _process(_delta: float) -> void:
	if _player == null:
		var players := get_tree().get_nodes_in_group("player")
		if players.is_empty():
			return
		_player = players[0] as Node3D
	if _player == null or not is_instance_valid(_player):
		return

	var d: float = global_position.distance_to(_player.global_position)
	if d > read_range:
		return

	# 第一次靠近给一次操作提示。不给的话，玩家只会敲，永远不知道能摸。
	# 原来是英文 "TOUCH PLATE — PRESS E TO READ."：那是开发提示，在对着玩家说话。
	# 改成"手的感觉"——牌子有凸字，是摸出来的。
	if not _hinted:
		_hinted = true
		TlaEvents.system_message.emit("这块牌子有凸字。按 E 摸。", 8)
		TlaEvents.action_changed.emit(&"read")

	if Input.is_action_just_pressed("place"):
		_read_plate()

func _read_plate() -> void:
	# 手指碰到板面的那一刻。这是"停下来读"唯一的声音证据——
	# 没有它，玩家按 E 之后只有文字浮出来，手是"不存在"的。
	TlaEvents.touch_read_started.emit()
	if managed_interaction:
		TlaNotes.remember("摸读：" + read_text)
		return
	if not _read:
		_read = true
		# 摸过之后板面文字留下来：这是"你已经知道这里写什么了"，
		# 不是"你又看了一遍"。两者在体验上不一样。
		var tw := create_tween()
		tw.tween_property(_label, "modulate:a", 0.85, 0.35)
		if _lines != null:
			var mat := _lines.material_override as StandardMaterial3D
			if mat != null:
				mat.albedo_color = TlaConfig.visual.wire_hidden.lerp(
					TlaConfig.visual.wire_lit, 0.55)
	TlaEvents.story_line.emit(read_text, 4.2)
	# 摸过才算记住。没摸过的牌子，在记录里不存在——这是这一关的全部难度来源。
	TlaEvents.action_changed.emit(&"read")
	TlaNotes.remember("摸读：" + read_text)
