extends Node3D
class_name CutsceneDirector

# 剧情关「盲道」的固定剧情导演。
#
# 这一段是"第一次独自上街"的三分钟：
#   踩上盲道 → 被撞倒 → 摔在地上摸着数车 → 被人扶着穿过车缝
#   → 撞上禁停牌 → 抬脚把牌子踹倒
#
# 与 v1 的两处根本区别：
#   1) **不切第三人称**。v1 从 4.2m 高空俯拍整个摩托车群，把主角永远拿不到的信息
#      直接送给玩家——那是用视觉特权替玩家作弊，也抵销了这一关全部的现实主义努力。
#      现在改为"摔在地上的视角"：相机降到 0.35m，贴地、侧倾，和躺着的人一样高。
#   2) **不写"睁开眼"**。主角是全盲，没有这个动作。他知道有车，是因为手撑在车轮上，
#      然后一辆一辆摸过去——所以显影也是一辆一辆亮起来的，由近及远，不是一次性全亮。
#
# 玩家的能动性放在"怎么走完剩下那段路"上，剧情本身不分支。

const REVEAL_STEP: float = 0.12      # 每辆车亮起的间隔

var _player: FirstPersonPlayer
var _helper: Node3D
var _phase: int = 0
var _fallen: bool = false

func _ready() -> void:
	# 玩家通常先于关卡挂载，但测试或热重载时顺序可能反过来。等几帧再放弃。
	var players: Array = []
	for i in range(10):
		players = get_tree().get_nodes_in_group("player")
		if not players.is_empty():
			break
		await get_tree().process_frame
	if players.is_empty():
		push_error("[STORY] 找不到玩家")
		return
	_player = players[0] as FirstPersonPlayer
	# 组里可能有非玩家类型（测试里的替身、其他关卡的残留节点）。
	# 转型失败时 _player 是 null，必须先挡掉再碰 head_camera。
	if _player == null:
		push_warning("[STORY] 组 player 里的第一个节点不是 FirstPersonPlayer，过场导演不启动")
		return
	_make_helper()
	_make_trigger("HitByMotorcycle", 18.0, _on_hit_by_motorcycle)
	# 搀扶在撞击流程里自动完成，不需要第二个触发点
	_make_trigger("HitTheSign", 41.4, _on_hit_the_sign)
	_intro()

# 出场第一句：交代"你怎么知道这是盲道"——靠脚，不靠看。
func _intro() -> void:
	await get_tree().create_timer(1.2).timeout
	TlaEvents.story_line.emit("脚底下的砖变了。凸点是横的。", 3.0)
	await get_tree().create_timer(3.2).timeout
	TlaNotes.remember("盲道砖的凸点是横的，顺着凸点走就是往前")

func _make_trigger(trigger_name: String, x: float, callback: Callable) -> void:
	var area := Area3D.new()
	area.name = trigger_name
	add_child(area)
	area.position = Vector3(x, 1.2, 0.0)
	area.collision_layer = 0
	area.collision_mask = 1
	var shape := BoxShape3D.new()
	# 触发盒放宽到 2m：原来只有 0.7m 厚，玩家可能先撞上摩托车才触发剧情，
	# 表现就是"路被车堵死、剧情没发生"。现在提前一大截触发。
	shape.size = Vector3(2.0, 2.6, 2.4)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	area.add_child(cs)
	area.body_entered.connect(callback)

# 搀扶者：线框人形。不需要脸——你能读出"一个人站在旁边、手搭在你肩上"就够了。
func _make_helper() -> void:
	_helper = Node3D.new()
	_helper.name = "Helper"
	add_child(_helper)
	_helper.visible = false

	var pts := PackedVector3Array()
	# 头
	PropFactory._circle_xy(pts, Vector3(0.0, 1.72, 0.0), 0.17, 14)
	# 身体
	PropFactory._box(pts, Vector3(0.0, 1.18, 0.0), Vector3(0.40, 0.82, 0.24))
	# 两条腿
	for z in [-0.11, 0.11]:
		PropFactory._seg(pts, Vector3(0.0, 0.78, z), Vector3(-0.06, 0.03, z))
	# 一只手伸向玩家（玩家在 +Z 侧）
	PropFactory._seg(pts, Vector3(0.0, 1.40, 0.16), Vector3(0.05, 1.45, 0.70))
	PropFactory._seg(pts, Vector3(0.0, 1.40, -0.16), Vector3(-0.22, 1.10, -0.30))

	var lines := MeshInstance3D.new()
	EdgeMeshFactory.apply_mesh(lines, EdgeMeshFactory.segments(pts))
	var mat := EdgeMeshFactory.line_material(TlaConfig.visual.wire_lit)
	mat.albedo_color.a = 0.85
	lines.material_override = mat
	_helper.add_child(lines)

# --- 第一段：撞上摩托车 ---
func _on_hit_by_motorcycle(body: Node3D) -> void:
	if body != _player or _phase != 0:
		return
	_phase = 1
	_player.set_physics_process(false)
	_player.set_process_input(false)
	_player.react_camera_impact("bump", 0.85)
	TlaEvents.story_line.emit("有什么东西撞了上来。", 1.4)
	await get_tree().create_timer(0.75).timeout

	_fall_to_ground()

	# 手撑在车轮上，才知道是车。显影由近及远、一辆一辆推开。
	var origin: Vector3 = _player.global_position
	_reveal_bikes_progressive(origin)
	_reveal_group("story_blind_path")
	TlaEvents.story_line.emit("你倒在地上。手撑到的地方是车轮。再往前，还是车轮。", 4.2)
	await get_tree().create_timer(1.6).timeout

	TlaEvents.story_line.emit("你数到第七辆，就不数了。", 2.6)
	await get_tree().create_timer(2.0).timeout

	_helper.visible = true
	_helper.global_position = Vector3(17.3, 0.0, -0.72)
	TlaEvents.story_line.emit("有人把你扶起来。‘还能走吗？’", 3.0)
	await get_tree().create_timer(1.5).timeout

	TlaEvents.story_line.emit("‘前面有车，跟着我。’", 2.6)
	await get_tree().create_timer(1.8).timeout

	_rise_to_stand()

	var walk := create_tween()
	walk.tween_property(_player, "global_position", Vector3(34.0, 0.1, 0.0), 3.6)
	walk.parallel().tween_property(_helper, "global_position", Vector3(33.3, 0.0, -0.72), 3.6)
	await walk.finished
	_helper.visible = false
	# 撞击时关掉了物理和输入，这里必须还回来。漏掉的表现是"搀扶结束后人卡在原地推不动"，
	# 看起来像空气墙，其实是 _physics_process 一直是 false。
	_player.set_process_input(true)
	_player.set_physics_process(true)
	TlaEvents.story_line.emit("你继续往前。手还搭在他袖子上。", 2.6)
	_phase = 2

# --- 第二段：撞上禁停牌 ---
func _on_hit_the_sign(body: Node3D) -> void:
	if body != _player or _phase != 2:
		return
	_phase = 3
	_player.set_physics_process(false)
	_reveal_group("story_sign")
	TlaEvents.story_line.emit("不要把电动车停在盲道上", 3.2)

	# 撞头时短暂失衡，统一由镜头设置控制。
	_player.react_camera_impact("wall", 0.75)
	await get_tree().create_timer(0.9).timeout

	# 原句是"这一次，你彻底怒了"——那是作者替玩家下的判断。
	# 改成动作：愤怒由"抬脚、踹倒"承担，不由形容词承担。
	TlaEvents.story_line.emit("额头撞在铁皮上。这一次你抬脚，把它踹倒了。", 4.0)
	await get_tree().create_timer(0.8).timeout

	# 牌子被踹倒：这是"怒"的唯一动作表达，不需要额外特效
	for node in get_tree().get_nodes_in_group("story_sign"):
		var sign_node := node as Node3D
		if sign_node != null:
			var fall := create_tween()
			fall.tween_property(sign_node, "rotation_degrees:z", -84.0, 0.75)
			fall.set_ease(Tween.EASE_IN)
	await get_tree().create_timer(1.3).timeout
	TlaEvents.story_line.emit("牌子的铁皮还在响。你从它上面跨过去。", 3.0)
	TlaNotes.remember("盲道走到这儿被一块禁停牌截断了")
	_player.set_physics_process(true)
	_phase = 4

# 先用轻微下沉和侧倾交代倒地，后续通过触摸与对白交代身体状态。
func _fall_to_ground() -> void:
	if _player == null:
		return
	_fallen = true
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(_player, "story_camera_offset", Vector3(0.0, -0.20, 0.0), 0.7).set_trans(Tween.TRANS_SINE)
	t.tween_property(_player, "story_camera_angles", Vector3(-0.06, 0.0, 0.10), 0.7).set_trans(Tween.TRANS_SINE)

# 站起来：回到原始眼高和水平视线。
func _rise_to_stand() -> void:
	if _player == null or not _fallen:
		return
	_fallen = false
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(_player, "story_camera_offset", Vector3.ZERO, 1.1).set_trans(Tween.TRANS_SINE)
	t.tween_property(_player, "story_camera_angles", Vector3.ZERO, 1.1).set_trans(Tween.TRANS_SINE)

# 逐辆显影：从手撑地的位置起，由近及远一辆一辆亮起来。
# 这不是特效节奏，是"摸"的节奏——手够到下一辆，下一辆才存在着。
func _reveal_bikes_progressive(origin: Vector3) -> void:
	var items: Array = []
	for node in get_tree().get_nodes_in_group("story_bikes"):
		var n3 := node as Node3D
		if n3 == null:
			continue
		var r := _reveal_of(node)
		if r == null:
			continue
		items.append({"r": r, "d": n3.global_position.distance_to(origin)})
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["d"]) < float(b["d"]))
	for it in items:
		var target := it["r"] as RevealTarget
		if target != null:
			target.trigger(1.0)
		await get_tree().create_timer(REVEAL_STEP).timeout

func _reveal_of(node: Node) -> RevealTarget:
	var r := node as RevealTarget
	if r == null:
		r = node.get_node_or_null("RevealTarget") as RevealTarget
	return r

func _reveal_group(group: String) -> void:
	for node in get_tree().get_nodes_in_group(group):
		var r := _reveal_of(node)
		if r != null:
			r.trigger(1.0)
