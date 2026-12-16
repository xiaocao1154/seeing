extends Node3D

var passed := 0
var failed := 0
var completions: Array[int] = []
var _player: FirstPersonPlayer

func _ready() -> void:
	call_deferred("_test")

func _test() -> void:
	var original: bool = TlaProgress.realism
	TlaEvents.level_completed.connect(_record)
	_condition_test()
	TlaProgress.realism = false
	await _appointment(false)
	TlaProgress.realism = true
	await _appointment(true)
	TlaProgress.realism = false
	await _market(false)
	TlaProgress.realism = true
	await _market(true)
	TlaProgress.realism = original
	print("[LIFE TEST] passed=%d failed=%d" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)

func _condition_test() -> void:
	var condition := LifeCondition.new()
	for i in range(40):
		condition.tick(0.1, true, true)
	_expect(condition.stamina < 0.55 and condition.fatigue > 0.35, "持续跑步消耗体力并积累疲劳")
	for i in range(100):
		condition.tick(0.1, false, false)
	_expect(condition.can_sprint() and condition.stamina > 0.97 and condition.fatigue < 0.05, "休息可恢复跑步")
	for i in range(14):
		condition.tap(true)
	_expect(condition.fatigue > 0.20 and condition.movement_scale() >= 0.85, "连续重敲产生疲劳，基础步行不被关闭")
	condition.noise = 0.95
	condition.familiarity = 0.10
	for i in range(140):
		condition.tick(0.1, true, false)
	_expect(condition.tension > 0.55, "陌生的噪声环境缺少线索时会紧张")
	for i in range(35):
		condition.confirm(0.95, true)
		condition.tick(0.1, true, false)
	_expect(condition.tension < 0.35, "可信触觉线索能降低紧张")

func _new_player() -> void:
	_player = (load("res://scenes/player.tscn") as PackedScene).instantiate() as FirstPersonPlayer
	add_child(_player)
	_player.rotation.y = -PI * 0.5

func _appointment(late: bool) -> void:
	_new_player()
	var level := Level31Builder.new()
	add_child(level)
	level.build()
	await _wait()
	var two_routes: Array = [
		[Vector2(2, 0), Vector2(9, -1.4), Vector2(33, -1.4), Vector2(39, 0)],
		[Vector2(2, 0), Vector2(2, -12.15), Vector2(21, -12.15), Vector2(22, -6.1), Vector2(32.8, -6.1), Vector2(34, 0), Vector2(39, 0)],
	]
	_expect(_can_follow(two_routes[0]) and _can_follow(two_routes[1]), "3-1 两条不同通道可通过玩家碰撞体")
	await _press_at(level, Level31Builder.PRESS_POINT, Vector3(39.9, 0.04, 1.0))
	_expect(level.signal_state == Level31Builder.SignalState.CLEARING, "在缘石前实际按 E 请求通行")
	var timeout := get_tree().create_timer(7, false, true)
	while timeout.time_left > 0.0 and level.signal_state != Level31Builder.SignalState.WALK:
		await get_tree().physics_frame
	_expect(level.signal_state == Level31Builder.SignalState.WALK, "先等车道清空再给通行信号")
	var parked := true
	for car in level._cars:
		parked = parked and absf(car.position.z) > 4.9 and car._crossing_hold
	_expect(parked and _can_follow([Vector2(41.2, 0), Vector2(57, 0)]), "通行期车辆在安全区外，护栏间可走通")
	await _press_at(level, Vector3(70.3, 0.51, 0.10), Vector3(69, 0.04, 0.10))
	_expect(not level.completed and not level.confirmed_clinic, "不摸正确门牌直接进前台无法办理")
	await _press_at(level, Level31Builder.CLINIC_POINT, Vector3(63.0, 0.04, 1.0))
	_expect(level.confirmed_clinic, "通过真实 E 交互确认卫生服务中心")
	if late:
		level.remaining = 0.0
	var count := completions.count(11)
	await _press_at(level, Vector3(70.3, 0.51, 0.10), Vector3(69, 0.04, 0.10))
	if late:
		_expect(level.checked_in and not level.completed, "错过预约后可改约，仍然可以继续这一关")
		await _press_at(level, Vector3(70.3, 0.51, 0.10), Vector3(69, 0.04, 0.10))
	_expect(completions.count(11) == count + 1 and level.branch == (&"rescheduled" if late else &"on_time"),
		"改约确认正常通关" if late else "按时到达正常通关")
	await _clear(level)

func _market(alternate: bool) -> void:
	_new_player()
	var level := Level32Builder.new()
	add_child(level)
	level.build()
	await _wait()
	_expect(_can_follow([Vector2(2,-5),Vector2(14,-5)]) and _can_follow([Vector2(2,1.4),Vector2(14,1.4)]),
		"市场的侧门和正门各自可进")
	await _press_at(level, Vector3(47.0,0.51,-4.0), Vector3(45.85,0.04,-4.0))
	_expect(not level.completed, "乱闯到出口不能代替买齐食材")
	await _press_at(level, Vector3(24.0,0.51,6.7), Vector3(22.98,0.04,6.7))
	_expect(level.cash == 12 and level.inventory.is_empty(), "缺货反馈不收钱")
	var complete_before := completions.count(12)
	if alternate:
		for i in range(3):
			await _press_at(level, Vector3(20,0.51,-7.8), Vector3(18.95,0.04,-7.8))
			await _press_at(level, Vector3(33,0.51,3.6), Vector3(31.95,0.04,3.6))
		# 两个摊轮流摸时不会直接购买，得在同一个报价上确认。
		for i in range(2):
			await _press_at(level, Vector3(20,0.51,-7.8), Vector3(18.95,0.04,-7.8))
		for i in range(2):
			await _press_at(level, Vector3(33,0.51,3.6), Vector3(31.95,0.04,3.6))
		_expect(level.inventory.get(&"vegetable") == "嫩生菜" and level.cash == 1, "真实模式可通过便宜豆腐和主街生菜的组合完成")
		await _press_at(level, Vector3(47.0,0.51,-4.0), Vector3(45.85,0.04,-4.0))
		_expect(completions.count(12) == complete_before + 1, "真实模式市场交付成功")
		await _clear(level)
		return
	for i in range(3):
		await _press_at(level, Vector3(16.8,0.51,5.0), Vector3(15.72,0.04,5.0))
	_expect(level.inventory.get(&"tofu") == "豆腐" and level.cash == 6, "E 先摸、再问价、最后确认购买")
	for i in range(3):
		await _press_at(level, Vector3(33,0.51,3.6), Vector3(31.95,0.04,3.6))
	_expect(not level.inventory.has(&"vegetable") and level.cash == 6, "预算不足不扣钱，仍可去找替代品")
	for i in range(3):
		await _press_at(level, Vector3(37,0.51,-6.2), Vector3(35.9,0.04,-6.2))
	_expect(level.inventory.get(&"vegetable") == "油麦菜" and level.cash == 1, "安静入口侧可以买到合理替代品")
	await _press_at(level, Vector3(47.0,0.51,-4.0), Vector3(45.85,0.04,-4.0))
	_expect(completions.count(12) == complete_before + 1 and level.completed, "购物清单齐全后可在出口完成")
	await _clear(level)

func _can_follow(waypoints: Array) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.29
	shape.height = 1.76
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = 1
	query.exclude = [_player.get_rid()]
	for i in range(waypoints.size() - 1):
		var a: Vector2 = waypoints[i]
		var b: Vector2 = waypoints[i + 1]
		query.transform = Transform3D(Basis.IDENTITY, Vector3(a.x, 0.93, a.y))
		query.motion = Vector3(b.x - a.x, 0, b.y - a.y)
		var sweep := get_world_3d().direct_space_state.cast_motion(query)
		if sweep.size() < 2 or sweep[0] < 0.999:
			print("  路线被挡：", a, " → ", b, " ", sweep)
			return false
	return true

func _press_at(level: LifeLevel, target: Vector3, at: Vector3) -> void:
	_player.position = at
	_player.velocity = Vector3.ZERO
	var delta := target - at
	_player.rotation.y = atan2(-delta.x, -delta.z)
	await _wait()
	var event := InputEventAction.new()
	event.action = "place"
	event.pressed = true
	level._unhandled_input(event)

func _clear(level: LifeLevel) -> void:
	level.queue_free()
	_player.queue_free()
	await process_frame_for_test()

func _wait() -> void:
	for i in range(4):
		await get_tree().physics_frame

func process_frame_for_test() -> void:
	await get_tree().process_frame
	await get_tree().process_frame

func _record(id: int, _kind: StringName) -> void:
	completions.append(id)

func _expect(value: bool, label: String) -> void:
	if value:
		print("  PASS  ", label)
		passed += 1
	else:
		push_error("FAIL  " + label)
		failed += 1
