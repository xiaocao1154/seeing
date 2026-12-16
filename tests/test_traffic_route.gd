extends Node3D

var _passed := 0
var _failed := 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	await _check_level("2-2", Level22Builder.new(), &"S22-FLOOR", 4, 0)
	await _check_level("2-4", Level24Builder.new(), &"S24-FLOOR", 0, 4)
	await _check_level("2-5", Level25Builder.new(), &"S25-FLOOR", 0, 3)
	await _check_level("3-1", Level31Builder.new(), &"街区路面", 2, 1)
	await _check_level("3-2", Level32Builder.new(), &"市场地面", 0, 5)
	print("[TRAFFIC ROUTE TEST] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _check_level(label: String, level: StructureBuilder, floor_name: StringName,
		expected_cars: int, expected_walkers: int) -> void:
	var player := preload("res://scenes/player.tscn").instantiate() as FirstPersonPlayer
	add_child(player)
	add_child(level)
	level.build()
	for i in range(3):
		await get_tree().physics_frame
	var floor_body := level.get_node_or_null(NodePath(floor_name)) as StaticBody3D
	_expect(floor_body != null, "%s 地面存在" % label)
	if floor_body != null:
		var exclusions: Array[RID] = [player.get_rid(), floor_body.get_rid()]
		for node in level.get_children():
			if node is StaticBody3D and node != floor_body and str(node.name).ends_with("-FLOOR"):
				exclusions.append((node as StaticBody3D).get_rid())
		var cars := 0
		var walkers := 0
		for node in level.get_children():
			if node is SilentVehicle:
				var car := node as SilentVehicle
				_check_route(label, car, car.travel_from, car.travel_to, exclusions)
				cars += 1
			elif node is CrowdWalker:
				var walker := node as CrowdWalker
				_check_route(label, walker, walker.travel_from, walker.travel_to, exclusions)
				walkers += 1
		_expect(cars == expected_cars and walkers == expected_walkers, "%s 检查全部车辆和行人" % label)
	if level is Level31Builder:
		_check_crossing(player)
	elif level is Level24Builder:
		await _check_station_contact(level, player)
	level.queue_free()
	player.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

func _check_route(label: String, actor: Area3D, from: Vector3, to: Vector3, exclusions: Array[RID]) -> void:
	var collider: CollisionShape3D
	for node in actor.get_children():
		if node is CollisionShape3D:
			collider = node as CollisionShape3D
			break
	var context := "%s %s (%s)" % [label, actor.name, from]
	if collider == null:
		_expect(false, "%s 缺少碰撞体" % context)
		return
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = collider.shape
	query.collision_mask = 1
	# 只检查墙、道具和其他实体，不把脚下接触的路面算成穿模。
	query.exclude = exclusions
	var steps := ceili(from.distance_to(to) / 0.1)
	var hits: Dictionary = {}
	var space := get_world_3d().direct_space_state
	for i in range(steps + 1):
		var position_on_route := from.lerp(to, float(i) / maxi(1, steps))
		query.transform = Transform3D(actor.global_basis, position_on_route) * collider.transform
		for hit in space.intersect_shape(query, 32):
			var body := hit["collider"] as Node
			hits[body.name] = true
	_expect(hits.is_empty(), "%s 沿整条路线无穿模，重叠物：%s" % [context, hits.keys()])

func _check_station_contact(level: Level24Builder, player: FirstPersonPlayer) -> void:
	var walker := level.get_node_or_null("S24-CROWD-3") as CrowdWalker
	if walker == null:
		_expect(false, "2-4 缺少第三股人流")
		return
	var contact := [false]
	walker.body_entered.connect(func(body: Node3D) -> void:
		if body == player:
			contact[0] = true
	)
	player.global_position = walker.global_position + Vector3.UP * 0.02
	for i in range(4):
		await get_tree().physics_frame
	_expect(contact[0], "2-4 第三股人流仍能与玩家发生实际接触")

func _check_crossing(player: FirstPersonPlayer) -> void:
	var space := get_world_3d().direct_space_state
	for z: float in [-5.0, 0.0, 5.0]:
		var ray := PhysicsRayQueryParameters3D.create(Vector3(43.2, 1.0, z), Vector3(55.9, 1.0, z),
			1, [player.get_rid()])
		var obstruction := space.intersect_ray(ray)
		if is_zero_approx(z):
			_expect(obstruction.is_empty(), "3-1 护栏之间的过街中心线保持畅通")
		else:
			_expect(not obstruction.is_empty() and str(obstruction["collider"].name).contains("封边"),
				"3-1 路口外仍有封边阻拦横穿，z=%.1f" % z)

func _expect(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		push_error("FAIL " + label)
