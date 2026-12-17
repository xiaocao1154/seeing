extends Node3D
class_name GlassDoor

# 没有警示条的玻璃门 —— 盲人撞玻璃的真实原因。
#
# 现实里这一条写在《无障碍设计规范》里：玻璃门必须贴防撞警示标志。
# 但商铺、写字楼、地铁出入口大量没贴。对看不见的人来说，一面透明玻璃
# 和一段空气在触觉上几乎一样：盲杖点地扫不到玻璃本身，只有"框"和"把手"是硬的。
#
# 所以在声呐里它必须是**空的**：
#   · 玻璃面板不挂 RevealTarget —— 敲它，没有任何回波，什么也不会亮。
#   · 只有铝框（竖梃/横梁）和门把手会亮。
#   · 你会先撞上它，然后才知道它一直在那儿。
#
# 靠近外门把手可用 E 推拉，原来的门前敲地也仍能开门。
# 门厅的感应门复用同一组玻璃与门扇，靠人接近触发。

const FRAME_MAT: StringName = &"metal"
const LEAF_WIDTH: float = 2.4
const KNOB_HEIGHT: float = 1.05
const HANDLE_REACH := 1.55
const PassageDoorController := preload("res://scripts/props/passage_door.gd")

var wall_width: float = 12.0
var wall_height: float = 3.2
var door_offset_z: float = 0.0
var _automatic := false

var _leaf: StaticBody3D
var _passage: PassageDoorController
var _opened: bool:
	get:
		return _passage != null and _passage.is_open()
var _bumped: bool = false

func setup(p_width: float, p_height: float, p_door_z: float = 0.0, automatic: bool = false) -> void:
	wall_width = p_width
	wall_height = p_height
	door_offset_z = p_door_z
	_automatic = automatic

func _ready() -> void:
	_build_frame()
	_build_leaf()
	_passage = PassageDoorController.new()
	_passage.name = "PassageDoor"
	add_child(_passage)
	# 感应门的门扇滑到侧玻璃后方，门扇位移和碰撞体同步。
	var travel := Vector3(0.0, 0.0, LEAF_WIDTH) if _automatic else Vector3.ZERO
	_passage.setup(_leaf, Vector3(0.16, wall_height, LEAF_WIDTH), _automatic, travel)
	_passage.opened.connect(_on_opened)
	if not _automatic:
		_build_bump_sense()
	TlaEvents.strike_hit.connect(_on_strike_hit)

# 固定玻璃：左右两片。铝框画出来，玻璃面留空。
func _build_frame() -> void:
	var side_w: float = (wall_width - LEAF_WIDTH) * 0.5
	if side_w > 0.05:
		_panel("GlassSideW", -LEAF_WIDTH * 0.5 - side_w * 0.5, side_w)
		_panel("GlassSideE", LEAF_WIDTH * 0.5 + side_w * 0.5, side_w)

# 几何以体心为原点建：碰撞盒和 RevealTarget 的 box 都会自动对中，
# 位置全部交给 body.position。之前把偏移写进顶点、body 留在原点，
# 结果是"看得见的面板"和"挡人的碰撞盒"错开 4 米——玩家能从玻璃边上的空气里走进商场。
func _panel(obj_name: String, center_z: float, width: float) -> void:
	var pts := PackedVector3Array()
	var h := wall_height
	var top := h * 0.5
	for z in [-width * 0.5, width * 0.5]:
		PropFactory._box(pts, Vector3(0.0, 0.0, z), Vector3(0.09, h, 0.09))
	PropFactory._box(pts, Vector3(0.0, top - 0.08, 0.0), Vector3(0.10, 0.16, width))
	PropFactory._box(pts, Vector3(0.0, -top + 0.06, 0.0), Vector3(0.10, 0.12, width))
	var body := PropFactory._make_body(obj_name, pts,
		Vector3(0.14, h, width), FRAME_MAT)
	add_child(body)
	body.position = Vector3(0.0, top, center_z)
	# 玻璃本体不参与显影：它根本不该有 RevealTarget。
	# 敲上去本来就该没有回波——"没有回波"这件事本身就是这一关的谜题。
	var reveal := body.get_node_or_null("RevealTarget")
	if reveal != null:
		body.remove_child(reveal)
		reveal.queue_free()

# 门扇的外观与碰撞都由同一个实体承载。
func _build_leaf() -> void:
	var pts := PackedVector3Array()
	var h := wall_height
	var top := h * 0.5
	for z in [-LEAF_WIDTH * 0.5, LEAF_WIDTH * 0.5]:
		PropFactory._box(pts, Vector3(0.0, 0.0, z), Vector3(0.09, h, 0.09))
	PropFactory._box(pts, Vector3(0.0, top - 0.08, 0.0), Vector3(0.10, 0.16, LEAF_WIDTH))
	# 门把手：横杆 + 立座。整面墙唯一"敲得响、摸得着"的地方。
	PropFactory._box(pts, Vector3(0.0, KNOB_HEIGHT - top, 0.72), Vector3(0.14, 0.07, 0.30))
	PropFactory._seg(pts, Vector3(0.0, KNOB_HEIGHT - top, 0.86),
		Vector3(0.0, KNOB_HEIGHT - top, 1.10))
	_leaf = PropFactory._make_body("GlassLeaf", pts, Vector3(0.16, h, LEAF_WIDTH), FRAME_MAT)
	add_child(_leaf)
	# 内门的轨道在固定玻璃后面，沿整条滑行路径与侧片保持净空。
	_leaf.position = Vector3(0.18 if _automatic else 0.0, top, door_offset_z)

# 撞上去之前，先让"杖"告诉你。现实中也是杖先碰到，不是耳朵。
func _build_bump_sense() -> void:
	var area := Area3D.new()
	area.name = "BumpSense"
	area.collision_layer = 0
	area.collision_mask = 1
	area.monitoring = true
	area.monitorable = false
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.8, 2.4, wall_width - 0.4)
	cs.shape = shape
	area.add_child(cs)
	# 玩家从 -X 方向来，感应盒贴在墙前
	area.position = Vector3(-0.75, 1.2, 0.0)
	add_child(area)
	area.body_entered.connect(_on_bump)

func _on_bump(body: Node3D) -> void:
	if _bumped or not body.is_in_group("player"):
		return
	_bumped = true
	TlaEvents.story_line.emit(
		"杖尖碰到玻璃。顺着门框找把手，走近后可以按 E 试推。", 4.2)

func _unhandled_input(event: InputEvent) -> void:
	if _automatic or not event.is_action_pressed("place"):
		return
	if not TlaInput.touch_enabled() and DisplayServer.get_name() != "headless" and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var player := get_tree().get_first_node_in_group("player") as FirstPersonPlayer
	if player == null or player.checklist_open() or not _can_touch_handle(player):
		return
	if not _opened:
		_passage.open_manually()
	elif _passage.close_manually():
		TlaEvents.latch_operated.emit()
		TlaEvents.system_message.emit("你把玻璃门拉上了。", 10)
	else:
		TlaEvents.system_message.emit("门口还有人，先别关。", 10)
	get_viewport().set_input_as_handled()

func _can_touch_handle(player: FirstPersonPlayer) -> bool:
	var eye := player.head_camera.global_position
	var knob := _handle_position()
	var direction := knob - eye
	if direction.length() > HANDLE_REACH or direction.normalized().dot(-player.head_camera.global_basis.z) < 0.35:
		return false
	var query := PhysicsRayQueryParameters3D.create(eye, knob, 1, [player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit["collider"] == _leaf

func _handle_position() -> Vector3:
	return to_global(Vector3(0.0, KNOB_HEIGHT, door_offset_z + 0.95))

func _on_strike_hit(point: Vector3, _normal: Vector3, _collider: Object,
		_is_heavy: bool) -> void:
	# 敲在玻璃门这一组上：额外叠一层玻璃的高频长尾。
	# 这不是"额外奖励"，是物理——玻璃门是铝框 + 玻璃，敲上去本来就是两个声音。
	# 而且这一层高频尾巴是玩家判断"这扇门有多大"的唯一依据：
	# 铝框只有一声短促的"当"，玻璃会"嗡"一会儿。
	if _collider is Node and (_collider as Node).get_parent() == self:
		TlaEvents.glass_knocked.emit(point, _is_heavy)
	if _automatic or _opened or _leaf == null:
		return
	var knob := _handle_position()
	var flat: float = Vector2(knob.x - point.x, knob.z - point.z).length()
	if flat > 1.7:
		return
	_passage.open_manually()

func _on_opened() -> void:
	TlaEvents.latch_operated.emit()
	if _automatic:
		TlaEvents.system_message.emit("感应门滑开了。", 10)
	else:
		TlaEvents.system_message.emit("门开了。把手一直在你右手边半米。", 14)
