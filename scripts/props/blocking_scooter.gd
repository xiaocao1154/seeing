extends StaticBody3D
class_name BlockingScooter

# 斜插在盲道正中的电动车。敲它，车主才会出来挪。
#
# 现实依据：盲道被电动车占用是最常见的一种。而"有人就在旁边"这件事很关键——
# 车不是没主的，是有人觉得"就停两分钟"。你敲它（等于用杖碰到它），
# 车主才发现挡了人。这一声敲，是盲人在现实里唯一能"叫醒"对方的方式。
#
# 玩法上它是这一关唯一的门：路被堵死，唯一解是敲它。

signal moved

var _triggered: bool = false
var _moved: bool = false
var _lines: MeshInstance3D

func _ready() -> void:
	add_to_group("blocking_scooters")
	add_to_group("trippable")
	_build()
	TlaEvents.strike_hit.connect(_on_strike_hit)

func _build() -> void:
	var pts := PackedVector3Array()
	var rear := Vector3(-0.62, 0.30, 0.0)
	var front := Vector3(0.62, 0.30, 0.0)
	for c in [rear, front]:
		PropFactory._circle_xy(pts, c, 0.28, 14)
		for i in range(6):
			var a := TAU * float(i) / 6.0
			PropFactory._seg(pts, c,
				c + Vector3(cos(a) * 0.24, sin(a) * 0.24, 0.0))
	PropFactory._box(pts, Vector3(-0.05, 0.48, 0.0), Vector3(0.76, 0.18, 0.30))
	PropFactory._box(pts, Vector3(0.36, 0.70, 0.0), Vector3(0.42, 0.09, 0.26))
	PropFactory._seg(pts, rear, Vector3(-0.16, 0.62, 0.0))
	PropFactory._seg(pts, Vector3(-0.16, 0.62, 0.0), front)
	PropFactory._seg(pts, front, Vector3(0.52, 1.02, 0.0))
	PropFactory._seg(pts, Vector3(0.52, 1.02, -0.28), Vector3(0.52, 1.02, 0.28))
	PropFactory._box(pts, Vector3(0.62, 1.04, 0.0), Vector3(0.34, 0.24, 0.36))
	PropFactory._seg(pts, Vector3(-0.12, 0.28, 0.0), Vector3(-0.12, 0.28, 0.34))
	PropFactory._circle_xy(pts, Vector3(-0.12, 0.28, 0.36), 0.09, 10)

	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.80, 1.30, 1.05)
	cs.shape = shape
	cs.position.y = 0.65
	add_child(cs)

	_lines = MeshInstance3D.new()
	_lines.name = "PropLines"
	EdgeMeshFactory.apply_mesh(_lines, EdgeMeshFactory.segments(pts))
	_lines.material_override = EdgeMeshFactory.line_material(TlaConfig.visual.wire_hidden)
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

	var reveal := RevealTarget.new()
	reveal.name = "RevealTarget"
	add_child(reveal)
	reveal.setup(_lines, solid, &"metal", 1.0, Vector3(1.8, 1.3, 1.05))
	set_meta("material_id", &"metal")

func _on_strike_hit(point: Vector3, _normal: Vector3, collider: Object,
		_is_heavy: bool) -> void:
	if _triggered or _moved:
		return
	# 杖头碰到的是别的东西（墙、旁边那辆车）就不算敲到这辆车。
	# 以前只看距离：敲旁边的墙也能把车主叫出来。
	#
	# 但敲地面和盲道仍然算：车就斜插在盲道上，盲人敲地是常态，
	# 这一关的解法本来就是"在车旁边敲"——第一版把地面也排除掉，
	# 实走路线当场卡死。
	if collider != null and collider != self and point.y > 0.25:
		return
	var flat: float = Vector2(point.x - global_position.x, point.z - global_position.z).length()
	if flat > 2.2:
		return
	_triggered = true
	_poke()

func _poke() -> void:
	# 先响一下（车被你敲到了），再有人说话，最后车才挪。
	# 三步的顺序不能省：直接挪车会让人以为"敲一下车就消失了"。
	TlaEvents.system_message.emit("你敲到了车。它挡着整条盲道。", 10)
	await get_tree().create_timer(1.1).timeout
	TlaEvents.story_line.emit("店里有人喊了一声：来了来了，马上挪。", 2.8)
	await get_tree().create_timer(2.2).timeout

	var target := global_position + Vector3(0.4, 0.0, 2.3)
	var tw := create_tween()
	tw.tween_property(self, "global_position", target, 1.2)
	await tw.finished

	for c in get_children():
		if c is CollisionShape3D:
			(c as CollisionShape3D).disabled = true
	_moved = true
	TlaEvents.story_line.emit("车挪开了半米。刚好够一个人侧身过去。", 3.0)
	await get_tree().create_timer(2.4).timeout

	# 全篇最冷的四秒。不辩解、不道歉、不总结，说完就完。
	# 这是现实里真会发生的对话，也是这一关唯一该有的"结果"。
	TlaEvents.story_line.emit("车主：‘你不会喊一声啊。’", 2.4)
	await get_tree().create_timer(2.0).timeout
	TlaEvents.story_line.emit("你：‘我喊了。’", 2.0)
	await get_tree().create_timer(1.8).timeout
	TlaEvents.story_line.emit("车倒出去了。你把杖往前放，杖头落回砖上。", 3.2)
	TlaNotes.remember("车是别人的。敲到它，人才会出来")
	moved.emit()
