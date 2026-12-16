extends Node3D

var _passed := 0
var _failed := 0
var _line := ""
var _requests := 0
var _player: FirstPersonPlayer

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	TlaEvents.story_line.connect(func(text: String, _seconds: float) -> void:
		_line = text
		if text.contains("哪边的出口人少"):
			_requests += 1)
	_player = (load("res://scenes/player.tscn") as PackedScene).instantiate() as FirstPersonPlayer
	add_child(_player)
	var clinic := Level31Builder.new()
	add_child(clinic)
	clinic.build()
	await _rest(clinic)
	await _elevator(clinic)
	clinic.queue_free()
	await clinic.tree_exited
	await get_tree().process_frame
	await _market_event()
	print("生活设施检查通过 %d 项，失败 %d 项" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _rest(clinic: Level31Builder) -> void:
	_place(Vector3(23.0, 0.04, -8.77), Vector3(23.0, 1.0, -9.7))
	await _frames(24)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _frames(6)
	clinic.condition.stamina = 0.13
	clinic.condition.fatigue = 0.73
	clinic.condition.tension = 0.72
	var appointment_time := clinic.remaining
	_key()
	_expect(clinic.condition.seated_rest and clinic.condition.stamina < 0.25, "E 开始休息，没有瞬间回满")
	var eye := _player.head_camera.position.y
	await _frames(55)
	_expect(clinic.condition.stamina > 0.34 and clinic.condition.fatigue < 0.68
		and clinic.condition.tension < 0.55, "安静处短时间休息能缓解疲劳和紧张")
	_expect(_player.head_camera.position.y < eye - 0.24 and clinic.remaining < appointment_time - 0.6,
		"坐下有身体反馈，预约继续计时")
	_key()
	_expect(not clinic.condition.seated_rest and _line.contains("继续走"), "同一长椅可以按 E 起身")
	_key()
	await _walk(10)
	_expect(not clinic.condition.seated_rest, "移动能立即结束休息")

func _elevator(clinic: Level31Builder) -> void:
	_place(Vector3(66, 0.04, 5.73), Vector3(67.25, 1.15, 5.73))
	await _walk(37)
	_expect(_player.global_position.x < 67.15, "未呼叫时实体门封住入口")
	_place(Vector3(66, 0.04, 6.27), Vector3(66.93, 1.15, 6.48))
	await _frames(5)
	_key()
	_expect(_line.contains("1 楼") and _line.contains("门开了"), "从候梯区呼叫后开门")
	_place(Vector3(66, 0.04, 5.73), Vector3(67.6, 1.15, 5.73))
	await _walk(48)
	_expect(_player.global_position.x > 67.8, "开门后可以实际走进轿厢")
	_place(Vector3(68.05, 0.04, 5.92), Vector3(68.8, 1.16, 6.66))
	await _frames(5)
	_key()
	_expect(_line.contains("已选 2 楼") and _player.global_position.y < 0.2, "选择二楼后先等电梯运行")
	await _frames(115)
	_expect(_player.global_position.y > 3.1 and _line.contains("2 楼到了"), "乘客到达二楼实际地面")
	_place(Vector3(68.48, 3.29, 5.73), Vector3(66.45, 4.40, 5.73))
	await _walk(43)
	_expect(_player.global_position.x < 67.1 and _player.global_position.y > 3.1, "二楼可以走出轿厢")
	_place(Vector3(68.05, 3.29, 5.92), Vector3(68.8, 4.41, 6.66))
	await _frames(5)
	_key()
	await _frames(115)
	_expect(_player.global_position.y < 0.2 and _line.contains("1 楼到了"), "能从二楼返回一楼")
	_expect(not clinic.confirmed_clinic and not clinic.completed, "可选电梯不会替代原报到任务")

func _market_event() -> void:
	var market := Level32Builder.new()
	add_child(market)
	market.build()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var shopper := market._other_shopper
	_place(shopper.global_position + Vector3(0, 0.04, -1.50), shopper.global_position)
	await _frames(10)
	_expect(_requests == 0, "买齐前旁边的路人不会打断")
	for target in [Vector3(20.0, 0.51, -7.8), Vector3(37.0, 0.51, -6.2)]:
		_place(Vector3(target.x - 1.05, 0.04, target.z), target)
		await _frames(6)
		for i in range(3):
			_key()
	_expect(market.inventory.size() == 2, "两处真实摊位均已完成付款")
	_place(shopper.global_position + Vector3(0, 0.04, -1.50), shopper.global_position)
	await _frames(20)
	_expect(_requests == 1 and not market._helped and not market.completed, "买齐后真实近处路人会主动询问")
	await _frames(12)
	_expect(_requests == 1, "一次游玩中路人只问一次")
	_place(shopper.global_position + Vector3(0, 0.04, -1.35), shopper.global_position)
	await _frames(5)
	_key()
	_expect(market._helped and not market.completed, "是否帮助依然由玩家选择")

func _place(at: Vector3, target: Vector3) -> void:
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	var direction := target - at
	_player.rotation.y = atan2(-direction.x, -direction.z)

func _key() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_E
	event.physical_keycode = KEY_E
	event.pressed = true
	get_window().push_input(event)
	var release := event.duplicate() as InputEventKey
	release.pressed = false
	get_window().push_input(release)

func _walk(frames: int) -> void:
	Input.action_press("move_up")
	await _frames(frames)
	Input.action_release("move_up")

func _frames(count: int) -> void:
	for i in range(count):
		await get_tree().physics_frame

func _expect(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
		print("通过：", message)
	else:
		_failed += 1
		push_error("失败：" + message)
