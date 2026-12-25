extends "res://tests/test_upper_guard.gd"

# 同一条无社区体力条的直道。只在各独立碰撞用例之间把角色放回起跑线。
var actions: Array[StringName] = []
var impacts: Array[String] = []
var contacts: Array[StringName] = []

func _run() -> void:
	TlaInjury.set_realism(false)
	TlaInput.set_touch_enabled(false)
	_box(Vector3(0, -0.5, 0), Vector3(40, 1, 60))
	_player = PLAYER.instantiate() as FirstPersonPlayer
	add_child(_player)
	TlaEvents.action_changed.connect(func(kind: StringName) -> void: actions.append(kind))
	TlaEvents.impact_hit.connect(func(kind: String, _force: float) -> void: impacts.append(kind))
	TlaEvents.market_contact.connect(func(kind: StringName) -> void: contacts.append(kind))
	await _frames(8)
	for spec in [["brake", KEY_SPACE],["rotate", KEY_R],["turn_left", KEY_COMMA],["turn_right", KEY_PERIOD],["field_guide", KEY_I],["map", KEY_M]]:
		_expect(InputMap.action_has_event(spec[0], _event(spec[1])), "键位 %s 已绑定" % spec[0])
	Input.action_press("brake")
	await _frames(4)
	Input.action_release("brake")
	_expect(not actions.has(&"brake"), "原地按空格不刷急停")
	Input.action_press("turn_left")
	await _frames(12)
	Input.action_release("turn_left")
	var yaw := _player.rotation.y
	_player.look_by(Vector2(0, 100))
	_key(KEY_R)
	_expect(yaw > 0.2 and is_equal_approx(_player.rotation.y, yaw) and is_zero_approx(_player.head_camera.rotation.x), "R 只回正俯仰")
	Input.action_press("turn_right")
	await _frames(12)
	Input.action_release("turn_right")
	_expect(absf(_player.rotation.y) < 0.01, "逗号与句号可以双向转头")
	Input.action_press("move_up")
	await _frames(30)
	var walk_speed := -_player.velocity.z
	Input.action_press("sprint")
	await _frames(1)
	_expect(_player._action_state != &"sprint" or -_player.velocity.z > walk_speed * 1.04, "实际速度高于步行才报冲刺")
	await _frames(34)
	var peak := -_player.velocity.z
	_expect(peak > walk_speed * 1.9 and actions.count(&"sprint") == 1, "旧关普通模式可跑且只提示一次")
	var start := _player.global_position
	Input.action_press("brake")
	await _frames(25)
	var dist := _player.global_position.distance_to(start)
	print("步行 %.2f m/s，奔跑 %.2f m/s，空格刹停 %.2f m" % [walk_speed, peak, dist])
	_expect(dist > 0.1 and dist < 0.6 and is_zero_approx(_player.velocity.z) and actions.count(&"brake") == 1, "按住 W 和 Shift 时仍能急停")
	Input.action_release("brake")
	await _frames(36)
	_expect(-_player.velocity.z > 6.0, "解除急停可再次奔跑")
	Input.action_press("sweep")
	await _frames(10)
	_expect(-_player.velocity.z < 1.3 and not _player._sprinting, "边冲边扫会主动收步")
	Input.action_release("sweep")
	Input.action_release("move_up")
	Input.action_release("sprint")
	await _frames(24)
	var cone := PropFactory.cone()
	cone.position = Vector3(0, 0, -3)
	add_child(cone)
	await _at_start()
	Input.action_press("move_up")
	await _frames(80)
	_expect(impacts.is_empty() and contacts == [&"trip"], "走路触碰路锥有提示，不摔、不算撞墙")
	Input.action_release("move_up")
	for real in [false, true]:
		TlaInjury.set_realism(real)
		await _at_start()
		Input.action_press("move_up")
		Input.action_press("sprint")
		var pre_hit := 0.0
		for i in 70:
			await _frames(1)
			pre_hit = maxf(pre_hit, -_player.velocity.z)
			if not impacts.is_empty():
				break
		_expect(impacts == ["trip"] and pre_hit > 4.0 and _player._market_fall_left > 0.45, "旧关冲刺撞上路锥，真实模式 %s" % real)
		_expect(_player.global_position.z < -2.3 and (TlaInjury.leg < 100.0) == real, "仅实体接触后绊倒，普通模式不扣身体读数")
		await _frames(20)
		_expect(not _player._sprinting and is_zero_approx(_player.velocity.z), "倒地后不能立即冲刺")
		Input.action_release("move_up")
		Input.action_press("move_down")
		await _frames(28)
		_expect(not _player._sprinting and _player.velocity.z > 0.2 and _player.velocity.z < walk_speed, "站稳前可慢退")
		await _frames(62)
		_expect(_player._sprinting and _player.velocity.z > 4.5 and impacts.size() == 1, "恢复后可跑，同次接触不重复结算")
		Input.action_release("sprint")
		Input.action_release("move_down")
	TlaInjury.set_realism(false)
	var pad := preload("res://scripts/ui/touch_controls.gd").new()
	add_child(pad)
	TlaInput.set_touch_enabled(true)
	pad.setup(_player, 1)
	await _frames(4)
	_expect(pad._zones.has(&"place"), "第一关触屏可按互动")
	_player.rotation.y = PI
	var stick := InputEventScreenTouch.new()
	stick.index = 2
	stick.pressed = true
	stick.position = pad._stick_center + Vector2.UP * pad._stick_radius * 1.32
	get_window().push_input(stick, true)
	await _frames(36)
	_expect(_player.velocity.z > 6.0, "旧关触屏外推可冲刺")
	stick.pressed = false
	get_window().push_input(stick, true)
	var release_at := _player.global_position
	await _frames(15)
	_expect(_player.global_position.distance_to(release_at) < 0.6 and is_zero_approx(_player.velocity.z), "摇杆松手短距离刹停")
	TlaInput.set_touch_enabled(false)
	var cover := PropFactory.manhole_cover()
	add_child(cover)
	_expect(not cover.is_in_group("trippable"), "平整井盖不属于绊脚物")
	print("跑步与绊倒 %d 项通过，%d 项失败" % [_passed, _failed])
	get_tree().quit(1 if _failed else 0)

func _at_start() -> void:
	_player.velocity = Vector3.ZERO
	_player.global_position = Vector3(0, 0.03, 0)
	_player.rotation.y = 0.0
	await _frames(20)
	impacts.clear()
	contacts.clear()
