extends "res://tests/test_upper_guard.gd"

var _kinds: Array[String] = []
var _story := ""

func _run() -> void:
	_box(Vector3(0, -0.5, 0), Vector3(24, 1, 32))
	TlaInjury.set_realism(true)
	TlaProgress.stable_camera = true
	TlaEvents.impact_hit.connect(func(kind: String, _force: float) -> void: _kinds.append(kind))
	TlaEvents.story_line.connect(func(line: String, _seconds: float) -> void: _story = line)
	for row in [
		[&"head", 1.62, 0.27, "market_head", "额角", 0.70],
		[&"chest", 1.11, 0.27, "market_chest", "胸口", 0.88],
		[&"trip", 0.15, 0.30, "trip", "脚尖", 1.20],
	]:
		var fixture := _box(Vector3(0, row[1], -3.0), Vector3(1.9, row[2], 0.28))
		fixture.set_meta("upper_hazard", "旧防护触发器，不应重复")
		fixture.set_meta("sprint_impact_zone", row[0])
		fixture.add_to_group("trippable")
		_player = PLAYER.instantiate() as FirstPersonPlayer
		add_child(_player)
		_player.condition = LifeCondition.new()
		_player.guard_enabled = true
		await _frames(10)
		_kinds.clear()
		Input.action_press("move_up")
		Input.action_press("sprint")
		for i in 100:
			await _frames(1)
			if not _kinds.is_empty():
				break
		_expect(_kinds == [row[3]] and _story.contains(row[4]) and _player._impact_lock > row[5],
			"真实冲刺撞到 %s，部位、提示与恢复时间一致" % row[0])
		_expect(not _player._sprinting and _player.velocity.length() < 1.5 and
			_player.visual_camera.transform == Transform3D.IDENTITY, "稳镜仍有减速，镜头不晃")
		if row[0] == &"trip":
			_expect(_player._market_fall_left > 0.4, "脚尖真实撞到障碍后有短暂倒地")
			Input.action_press("sweep")
			await _frames(4)
			_expect(_player._action_state == &"sweep" and _player.visual_camera.transform == Transform3D.IDENTITY,
				"倒地没有禁用盲杖，稳镜不产生下沉")
			Input.action_release("sweep")
		await _frames(110)
		_expect(_player._market_fall_left == 0.0, "接地后自行恢复")
		_expect(_kinds.size() == 1, "一直顶住不重复结算（包括旧撞墙／绊倒）")
		Input.action_release("sprint")
		Input.action_release("move_up")
		_player.queue_free()
		fixture.queue_free()
		await _frames(2)
	# Unmarked flat paving along the approach is not an impact; guarded marked contact is not a crash.
	var tile := _box(Vector3(0, -0.08, -1), Vector3(2, 0.16, 0.4))
	var edge := _box(Vector3(0, 1.52, -3), Vector3(1.9, 0.3, 0.27))
	edge.set_meta("sprint_impact_zone", &"head")
	_player = PLAYER.instantiate() as FirstPersonPlayer
	add_child(_player)
	_player.condition = LifeCondition.new()
	_player.guard_enabled = true
	TlaEvents.tactile_feedback.connect(func(line: String) -> void: _last_touch = line)
	await _frames(10)
	_kinds.clear()
	Input.action_press("move_up")
	Input.action_press("sprint")
	await _frames(13)
	_expect(_kinds.is_empty() and _player._sprinting, "无标记的平地拼缝不误判")
	Input.action_press("upper_guard")
	await _frames(120)
	_expect(_player.guarding and _last_touch.contains("前臂") and _kinds.is_empty(), "同按跑步时护身慢行安全")
	Input.action_release("move_up")
	Input.action_release("sprint")
	Input.action_release("upper_guard")
	_expect(TlaInjury.head == 100.0 and TlaInjury.torso == 100.0 and TlaInjury.leg == 100.0,
		"即使真实模式，标记碰撞也不扣身体状态")
	tile.queue_free()
	var accidents: Array[bool] = []
	_player.market_accident.connect(func(_zone: StringName, severe: bool) -> void: accidents.append(severe))
	for i in 3:
		Input.action_press("move_down")
		await _frames(47)
		Input.action_release("move_down")
		Input.action_press("move_up")
		Input.action_press("sprint")
		for j in 110:
			await _frames(1)
			if accidents.size() > i:
				break
		_expect(accidents.size() == i + 1 and accidents[i] == (i == 2),
			"主动退开再冲撞：第 %d 次头撞只结算一次，第三次才严重" % (i + 1))
		if i == 1:
			_expect(_story.contains("头有点晕") and _player._impact_lock > 1.5
				and _player.visual_camera.transform == Transform3D.IDENTITY, "第二次头撞有更长恢复，但稳镜无晃动")
		Input.action_release("sprint")
		await _frames(120)
		Input.action_release("move_up")
	_expect(_player._market_failed and not _player._sprinting, "第三次事故后停止冲刺，等待关卡处理")
	var old_y := _player.rotation.y
	_player.look_by(Vector2(30, 0))
	Input.action_press("move_down")
	await _frames(27)
	Input.action_release("move_down")
	_expect(not is_equal_approx(old_y, _player.rotation.y) and _player.velocity.length() > 0.5,
		"交给关卡处理前仍可转头和后退")
	_player.reset_market_accidents()
	Input.action_press("sprint")
	Input.action_press("move_down")
	await _frames(8)
	_expect(_player._sprinting and _player._market_head_hits == 0, "同角色重试可恢复冲刺、清除头撞记录")
	Input.action_release("sprint")
	Input.action_release("move_down")
	print("市场冲撞核心验证通过 %d 项，失败 %d 项" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
