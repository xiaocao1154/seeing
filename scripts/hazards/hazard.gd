extends Area3D
class_name Hazard

# 隐藏致命物。用户要求"增加一些可能会导致用户死亡的隐藏东西"。
# 设计原则：危险必须**可以被发现**，但不能白送。
#   1) 平时几乎全黑——和所有其他结构一样，不敲就看不见。
#   2) 敲上去有正常声呐回波，井筒/垂线轮廓会亮一下 → 玩家有机会提前发现。
#   3) 视觉上和同区域的安全物成对出现（井盖 vs 无盖井），靠对比读懂危险。
# 踩中只死一次，2.6 秒后重开本关，不惩罚存档、不回头跑整章。

@export var style: StringName = &"open_manhole"
@export var death_reason: String = "脚步落空。"
@export var material_id: StringName = &"metal"

var _reveal: RevealTarget

func _ready() -> void:
	add_to_group("hazards")
	monitoring = true
	monitorable = false
	collision_layer = 0
	collision_mask = 1  # player
	_build_visual()
	body_entered.connect(_on_body_entered)

func _build_visual() -> void:
	var pts := PackedVector3Array()
	var bound := Vector3.ONE
	match style:
		&"open_manhole":
			# 井口 + 两段向内缩的井壁：敲亮后能看出这是个洞，不是一块板
			PropFactory._circle_xz(pts, Vector3(0.0, 0.01, 0.0), 0.50, 20)
			PropFactory._circle_xz(pts, Vector3(0.0, -0.30, 0.0), 0.44, 20)
			PropFactory._circle_xz(pts, Vector3(0.0, -0.70, 0.0), 0.32, 16)
			for i in range(8):
				var a := TAU * float(i) / 8.0
				PropFactory._seg(pts,
					Vector3(cos(a) * 0.50, 0.01, sin(a) * 0.50),
					Vector3(cos(a) * 0.32, -0.70, sin(a) * 0.32))
			bound = Vector3(1.0, 0.1, 1.0)
		&"live_wire":
			# 垂落的电线：从上方斜着垂到膝盖高度，末端有断口
			PropFactory._seg(pts, Vector3(-0.9, 2.9, 0.0), Vector3(-0.3, 1.9, 0.1))
			PropFactory._seg(pts, Vector3(-0.3, 1.9, 0.1), Vector3(0.1, 0.8, -0.1))
			PropFactory._seg(pts, Vector3(0.1, 0.8, -0.1), Vector3(0.35, 0.45, 0.0))
			for i in range(4):
				var a := TAU * float(i) / 4.0
				PropFactory._seg(pts, Vector3(0.35, 0.45, 0.0),
					Vector3(0.35 + cos(a) * 0.13, 0.45 + sin(a) * 0.13, 0.0))
			bound = Vector3(2.6, 2.9, 0.6)
		&"loose_sign":
			# 松动的广告牌：整块歪着，底下一个角已经翘起
			PropFactory._box(pts, Vector3(0.0, 1.7, 0.0), Vector3(1.8, 1.1, 0.12))
			PropFactory._seg(pts, Vector3(-0.8, 0.0, 0.0), Vector3(-0.55, 1.2, 0.0))
			PropFactory._seg(pts, Vector3(0.8, 0.0, 0.0), Vector3(0.55, 1.2, 0.0))
			bound = Vector3(2.0, 2.3, 0.8)
		_:
			PropFactory._circle_xz(pts, Vector3(0.0, 0.01, 0.0), 0.45, 16)
			bound = Vector3(1.0, 0.1, 1.0)

	var lines := MeshInstance3D.new()
	EdgeMeshFactory.apply_mesh(lines, EdgeMeshFactory.segments(pts))
	lines.material_override = EdgeMeshFactory.line_material(TlaConfig.visual.wire_hidden)
	add_child(lines)

	# 同道具：井口必须看起来是"空的"，不能塞一个实体盒进去。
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

	var shape := BoxShape3D.new()
	# 触发盒比视觉小：不用擦到边就死
	shape.size = bound * Vector3(0.82, 1.0, 0.82)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	add_child(cs)

	_reveal = RevealTarget.new()
	_reveal.name = "RevealTarget"
	add_child(_reveal)
	_reveal.setup(lines, solid, material_id, bound.length() * 0.5, bound)

func _on_body_entered(body: Node3D) -> void:
	if not body.is_in_group("player"):
		return
	TlaEvents.player_died.emit(death_reason, String(style))
