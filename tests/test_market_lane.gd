extends Node

const MAIN := preload("res://scenes/main.tscn")
var _kinds: Array[String] = []
var _last_story := ""
var _passed := 0
var _failed := 0
var _player: FirstPersonPlayer

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	TlaProgress.select(17)
	TlaProgress.enter_level(17, true, true)
	TlaProgress.stable_camera = true
	TlaEvents.impact_hit.connect(func(kind: String, _severity: float) -> void: _kinds.append(kind))
	TlaEvents.story_line.connect(func(line: String, _duration: float) -> void: _last_story = line)
	var main := MAIN.instantiate()
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	var day := get_tree().get_first_node_in_group("life_levels") as NeighborhoodLevel
	_player = day.perception.player
	await _frames(35)
	# 在真实北门与东侧通道定位，之后一直由物理按键走动，而非直接调用撞击函数。
	await _position(26.0, 72.6)
	Input.action_press("move_up")
	await _frames(160)
	Input.action_release("move_up")
	print("宽道实走终点：", _player.global_position, " 事件：", _kinds)
	_expect(_player.global_position.z > 79.5 and _kinds.is_empty(), "从北门沿宽道连续入场，无误判或阻塞")
	await _run_into(29.44, 74.65, "market_head")
	_expect(_last_story.contains("额角") and _player._market_head_hits == 1, "真实遮棚横杆只算一次头撞")
	await _frames(145)
	await _run_into(29.44, 77.43, "market_chest")
	_expect(_last_story.contains("胸口"), "真实木架沿归到胸部")
	await _frames(145)
	await _run_into(29.44, 79.02, "trip")
	_expect(_player._market_fall_left > 0.0 and _player.visual_camera.transform == Transform3D.IDENTITY,
		"真实低筐绊倒会暂时停步，稳镜不晃")
	await _frames(5)
	_expect(is_instance_valid(day._market_aid_point) and TlaProgress.market_care(17).is_empty(),
		"摔倒开放值班台，不擅自计费")
	await _position(28.40, 73.65)
	_player.rotation.y = 0.0
	await _frames(8)
	_interact()
	_expect(TlaProgress.market_care(17).is_empty() and _last_story.contains("28 元"), "第一次询问只说明选择")
	_interact()
	_interact()
	_expect(TlaProgress.market_care(17).get("fee", -1) == 28, "确认才记虚构的 28 元，不重复累计")
	await _frames(145)
	await _run_into(29.44, 74.65, "market_head")
	_expect(_player._market_head_hits == 2, "离开后再撞才算第二次")
	await _frames(145)
	await _run_into(29.44, 74.65, "market_head")
	_expect(TlaProgress.market_care(17).get("fee", -1) == 68 and _last_story.contains("爸爸"),
		"第三次失败接到爸爸剧情，只升级账单而不叠加")
	await _frames(290)
	var retry := get_tree().get_first_node_in_group("life_levels") as NeighborhoodLevel
	_expect(is_instance_valid(retry) and retry != day and retry.level_id == 17 and not get_tree().paused
		and retry.perception.player._market_head_hits == 0 and TlaProgress.market_care(17).get("fee", -1) == 68,
		"重回当天家门口，能照常走路，保留费用记录")
	if is_instance_valid(retry):
		_expect(retry._market_family_line().contains("妈妈"), "回家有家人回应事故")
		TlaProgress.selected_level = 17
		retry.finish_task("测试：已回到家")
		await _frames(275)
		_expect(_last_story.contains("账本"), "连玩桥接到下一关之前延续家里账本")
		await _frames(440)
		var next_day := get_tree().get_first_node_in_group("life_levels") as NeighborhoodLevel
		_expect(is_instance_valid(next_day) and next_day.level_id == 18, "连玩进入同一条路前篇")
	print("市场窄道整关联调通过 %d 项，失败 %d 项" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _position(x: float, z: float) -> void:
	_player.velocity = Vector3.ZERO
	_player.rotation.y = PI
	_player.global_position = Vector3(x, 0.06, z)
	await _frames(14)
	_kinds.clear()

func _run_into(x: float, z: float, wanted: String) -> void:
	await _position(x, z)
	Input.action_press("move_up")
	Input.action_press("sprint")
	for i in 100:
		await _frames(1)
		if _kinds.has(wanted):
			break
	Input.action_release("move_up")
	Input.action_release("sprint")
	print("撞击实走终点：", wanted, " ", _player.global_position, " 事件：", _kinds)
	_expect(_kinds.count(wanted) == 1, "物理冲刺命中 %s" % wanted)

func _interact() -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_E
	key.physical_keycode = KEY_E
	key.pressed = true
	get_window().push_input(key)
	var released := key.duplicate() as InputEventKey
	released.pressed = false
	get_window().push_input(released)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _expect(ok: bool, description: String) -> void:
	print(("通过 " if ok else "失败 ") + description)
	if ok:
		_passed += 1
	else:
		_failed += 1
