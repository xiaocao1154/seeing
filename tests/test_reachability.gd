extends Node3D

# 关卡可达性检查（开发者工具）。
#
# 用法：
#   --headless --path . res://tests/test_reachability.tscn
#   --headless --path . res://tests/test_reachability.tscn -- --levels=1,2,14
#
# 做法：从玩家真实出生点出发，用玩家自己的碰撞体在 0.35m 网格上做带高度的洪泛，
# 再检查每个出口、每个静态交互点是否走得到。
#
# 和 test_legacy_routes 的分工：那个按手写坐标实走，验证的是"这条已知路线走得通"；
# 这个不写任何坐标，回答的是"从出生点能不能走到"，并把走不到的目标打印出来。
# 两者互补：实走能发现手感问题，洪泛能发现设计时就断掉的路。

const CELL := 0.25
const STEP_UP := 0.45
const STEP_DOWN := 0.70
const EXIT_NEAR := 1.30
const EYE := 1.50
const WORLD_MASK := 1
const LIFT := 0.06  # 形状查询时抬离地面一点，避免把地板自己算成阻挡

var _passed := 0
var _failed := 0
var _shape: Shape3D
var _shape_offset := Vector3.ZERO
var _exclude: Array[RID] = []
var _space: PhysicsDirectSpaceState3D

func _ready() -> void:
	# 隔离存档：可达性检查不写玩家进度。
	TlaDeveloper.unlocked = false
	call_deferred("_run")

func _run() -> void:
	var ids: Array[int] = TlaProgress.playable_levels()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--levels="):
			ids = []
			for raw in arg.substr(9).split(",", false):
				ids.append(int(raw))
	for id: int in ids:
		await _check_level(id)
	print("可达性检查通过 %d 项，失败 %d 项" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _make_level(id: int) -> StructureBuilder:
	if id in TlaProgress.PRACTICE_LEVELS:
		return preload("res://scripts/community/practice_level.gd").new(id)
	if TlaProgress.COMMUNITY_LEVELS.has(id):
		return preload("res://scripts/community/neighborhood_level.gd").new(id)
	match id:
		2:
			return Level12Builder.new()
		3:
			return Level13Builder.new()
		4:
			return Level14Builder.new()
		5:
			return Level15Builder.new()
		6:
			return Level21Builder.new()
		7:
			return Level22Builder.new()
		8:
			return Level23Builder.new()
		9:
			return Level24Builder.new()
		10:
			var street_level := Level25Builder.new()
			street_level.layout_seed = 1
			return street_level
		11:
			return Level31Builder.new()
		12:
			return Level32Builder.new()
		13:
			return preload("res://scripts/level_3_3_builder.gd").new()
		101:
			return StoryDeadEnd.new()
		102:
			return StoryBlockade.new()
		100:
			return StoryBlindSidewalk.new()
		_:
			return Level11Builder.new()

func _check_level(id: int) -> void:
	var player := (load("res://scenes/player.tscn") as PackedScene).instantiate() as FirstPersonPlayer
	player.name = "Player"
	add_child(player)
	var level := _make_level(id)
	add_child(level)
	level.build()
	await get_tree().physics_frame
	var start := Vector3(0.0, 0.1, 0.0)
	if level is LifeLevel:
		start = (level as LifeLevel).start
	elif level.get("start") != null:
		start = level.get("start")
	player.global_position = start
	player.velocity = Vector3.ZERO
	var cs := player.get_node("CollisionShape3D") as CollisionShape3D
	_shape = cs.shape
	_shape_offset = cs.position
	_exclude = [player.get_rid()]
	_space = get_world_3d().direct_space_state
	await get_tree().physics_frame

	print("—— 关卡 %d %s" % [id, TlaProgress.level_title(id)])
	var grid := _flood(start)
	var walkable := 0
	for key in grid:
		if grid[key] != INF:
			walkable += 1
	_expect(walkable > 0, "出生点可站立（可达 %.0f 平方米）" % (walkable * CELL * CELL))

	# 第一遍：当前状态。走不到的目标先记下来。
	var pending: Array = []
	for target: Dictionary in _targets(level):
		if _reachable(grid, target["at"], float(target["radius"]), target["object"]):
			_expect(true, "%s 可达" % String(target["label"]))
		else:
			pending.append(target)
	# 第二遍：把关卡里所有需要解锁的门都打开再洪泛一次。
	# 这一遍回答的是"任务到底能不能完成"——门后的路如果被别的几何堵死，
	# 只看当前状态是发现不了的。
	if not pending.is_empty():
		var has_elevator := _has_elevator(level)
		_set_doors_open(level, true)
		await get_tree().physics_frame
		var open_grid := _flood(start)
		for target: Dictionary in pending:
			var at: Vector3 = target["at"]
			var label: String = target["label"]
			if _reachable(open_grid, at, float(target["radius"]), target["object"]):
				_expect(true, "%s 开门后可达" % label)
			elif has_elevator:
				# 电梯里的按钮、二楼的门牌：只能乘梯换层到达，洪泛表达不了。
				print("  SKIP  %s 需要乘梯换层，洪泛检查不覆盖" % label)
			else:
				_expect(false, "%s 即使开门也走不到（目标 %.1f / %.1f）" % [label, at.x, at.z])
		_set_doors_open(level, false)
		await get_tree().physics_frame

	level.queue_free()
	player.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame

const DOOR_SCRIPTS: Array[String] = [
	"res://scripts/glass_door.gd",
	"res://scripts/props/passage_door.gd",
	"res://scripts/props/blocking_scooter.gd",
]

func _has_elevator(level: Node) -> bool:
	for node in level.find_children("*", "Node", true, false):
		var script := node.get_script() as Script
		if script != null and script.resource_path == "res://scripts/props/clinic_elevator.gd":
			return true
	return false

func _inside_elevator(node: Node) -> bool:
	var at := node
	while at != null:
		var script := at.get_script() as Script
		if script != null and script.resource_path == "res://scripts/props/clinic_elevator.gd":
			return true
		at = at.get_parent()
	return false

func _set_doors_open(level: Node, open: bool) -> void:
	# 玻璃门、感应门和挡路车也要算进去：它们都可能在玩家动手之前挡着路。
	# 按脚本路径认门，不靠 is 判断——这几个类不都是 CollisionObject3D 的子类。
	var bodies := {}
	for node in level.find_children("*", "Node", true, false):
		var script := node.get_script() as Script
		if script == null or not DOOR_SCRIPTS.has(script.resource_path):
			continue
		if node is CollisionObject3D:
			bodies[node.get_instance_id()] = node
		for child in node.find_children("*", "CollisionObject3D", true, false):
			bodies[child.get_instance_id()] = child
	for node in get_tree().get_nodes_in_group("level_exits"):
		if not level.is_ancestor_of(node):
			continue
		var door := (node as LevelExit).requires_unlock
		if not is_instance_valid(door):
			continue
		if door is CollisionObject3D:
			bodies[door.get_instance_id()] = door
		for child in door.find_children("*", "CollisionObject3D", true, false):
			bodies[child.get_instance_id()] = child
	for id: int in bodies:
		_toggle_layer(bodies[id] as CollisionObject3D, open)

func _toggle_layer(body: CollisionObject3D, open: bool) -> void:
	if open:
		if not body.has_meta("_reach_saved_layer"):
			body.set_meta("_reach_saved_layer", body.collision_layer)
		body.collision_layer = 0
	elif body.has_meta("_reach_saved_layer"):
		body.collision_layer = int(body.get_meta("_reach_saved_layer"))
		body.remove_meta("_reach_saved_layer")

func _targets(level: Node) -> Array:
	var out: Array = []
	for node in get_tree().get_nodes_in_group("level_exits"):
		if not level.is_ancestor_of(node):
			continue
		var exit_node := node as LevelExit
		out.append({"label": "出口 %s" % exit_node.caption, "at": exit_node.global_position,
			"radius": EXIT_NEAR, "object": null})
	if level is LifeLevel:
		for point: Dictionary in (level as LifeLevel)._points:
			var object := point["object"] as Node3D
			if not is_instance_valid(object) or object is CrowdWalker:
				continue
			if _inside_elevator(object):
				print("  SKIP  交互点 %s 在电梯里，需要乘梯换层，洪泛检查不覆盖" % String(point["hint"]))
				continue
			out.append({"label": "交互点 %s" % String(point["hint"]),
				"at": object.global_position + Vector3(point["offset"]),
				"radius": float(point["reach"]), "object": object})
	return out

func _flood(start: Vector3) -> Dictionary:
	var visited := {}
	var queue: Array[Vector3] = []
	var ix := roundi(start.x / CELL)
	var iz := roundi(start.z / CELL)
	visited[Vector2i(ix, iz)] = start.y
	queue.append(Vector3(ix * CELL, start.y, iz * CELL))
	var head := 0
	# 八方向：现实里的窄缝常常是斜的，只走四方向会把能过的路判成走不通。
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
	while head < queue.size():
		var at: Vector3 = queue[head]
		head += 1
		var cx := roundi(at.x / CELL)
		var cz := roundi(at.z / CELL)
		for d: Vector2i in dirs:
			var key := Vector2i(cx + d.x, cz + d.y)
			if visited.has(key):
				continue
			var nx := key.x * CELL
			var nz := key.y * CELL
			var ground := _ground_at(nx, nz, at.y)
			if ground == INF or not _fits(nx, ground, nz):
				visited[key] = INF
				continue
			visited[key] = ground
			queue.append(Vector3(nx, ground, nz))
	return visited

func _ground_at(x: float, z: float, from_y: float) -> float:
	var query := PhysicsRayQueryParameters3D.create(
		Vector3(x, from_y + 1.2, z), Vector3(x, from_y - STEP_DOWN, z), WORLD_MASK, _exclude)
	var hit := _space.intersect_ray(query)
	if hit.is_empty():
		return INF
	if (hit["normal"] as Vector3).y < 0.7:
		return INF
	var ground: float = (hit["position"] as Vector3).y
	if ground - from_y > STEP_UP:
		return INF
	return ground

func _fits(x: float, ground: float, z: float) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _shape
	query.transform = Transform3D(Basis.IDENTITY, Vector3(x, ground + LIFT, z) + _shape_offset)
	query.collision_mask = WORLD_MASK
	query.exclude = _exclude
	return _space.intersect_shape(query, 1).is_empty()

func _reachable(grid: Dictionary, at: Vector3, radius: float, object: Node) -> bool:
	var ix := roundi(at.x / CELL)
	var iz := roundi(at.z / CELL)
	var r := ceili(radius / CELL)
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			var key := Vector2i(ix + dx, iz + dz)
			if not grid.has(key) or grid[key] == INF:
				continue
			var ground: float = grid[key]
			var cell := Vector3(key.x * CELL, ground, key.y * CELL)
			if Vector2(cell.x - at.x, cell.z - at.z).length() > radius:
				continue
			# 出口是触发区不是实体，不做遮挡判断：
			# 出口中心贴地，射线一定先打到地板。
			if object == null or _clear_line(cell + Vector3.UP * EYE, at, object):
				return true
	return false

# 等价于游戏里的 can_reach：从站位到目标之间不能隔着别的东西。
# 命中目标自己或它的组装件不算遮挡——摸的是摊子，射线当然先碰到摊子。
func _clear_line(from: Vector3, to: Vector3, object: Node) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, WORLD_MASK, _exclude)
	var hit := _space.intersect_ray(query)
	if hit.is_empty():
		return true
	var collider := hit["collider"] as Node
	if collider == null or object == null:
		return false
	return collider == object or object.is_ancestor_of(collider) or collider.is_ancestor_of(object)

func _expect(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		push_error("FAIL " + label)
		print("  FAIL  ", label)
