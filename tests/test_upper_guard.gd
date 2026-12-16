extends Node3D

const PLAYER := preload("res://scenes/player.tscn")
var _player: FirstPersonPlayer
var _last_touch := ""
var _impacts: Array[float] = []
var _passed := 0
var _failed := 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	_box(Vector3(0, -0.5, 0), Vector3(24, 1, 24))
	var ledge := _box(Vector3(0, 1.52, -2), Vector3(1.65, 0.3, 0.25))
	ledge.set_meta("upper_hazard", "突出的柜门")
	_player = PLAYER.instantiate() as FirstPersonPlayer
	add_child(_player)
	_player.condition = LifeCondition.new()
	_player.condition.familiarity = 1.0
	_player.checklist = BrailleChecklist.new()
	_player.add_child(_player.checklist)
	TlaEvents.tactile_feedback.connect(func(line: String) -> void: _last_touch = line)
	TlaEvents.impact_hit.connect(func(_kind: String, strength: float) -> void: _impacts.append(strength))
	await _frames(8)
	_expect(InputMap.action_has_event("upper_guard", _event(KEY_B)) and InputMap.action_has_event("stow_bag", _event(KEY_H)),
		"两个动作都经统一输入绑定")
	Input.action_press("upper_guard")
	await _frames(3)
	_expect(not _player.guarding, "未启用上身防护的关卡保持旧操作")
	_player.guard_enabled = true
	Input.action_press("move_up")
	Input.action_press("sprint")
	await _frames(20)
	_expect(_player.guarding and _player.velocity.length() < TlaConfig.perception.walk_speed
		and _player.velocity.length() > 1.0 and not _player._sprinting, "抬臂时能慢走，同时按跑步也不会冲刺")
	var arm := _player.head_camera.get_node("ProtectiveArm") as Node3D
	_expect(arm.visible and arm.position.y > -0.2 and _player.probe.visible and _impacts.is_empty(),
		"左臂抬起时保留右手盲杖，远处障碍没有触碰反馈")
	Input.action_release("sprint")
	await _frames(72)
	_expect(_impacts.size() == 1 and _impacts[0] < 0.15 and _last_touch.contains("前臂")
		and _player.condition.tension < 0.01, "正面先碰到前臂，贴着同一物体不重复结算")
	_expect(_player.global_position.z > -1.65 and _player.global_position.z < -1.42,
		"防护状态仍受实体阻挡")
	Input.action_release("upper_guard")
	Input.action_release("move_up")
	await _frames(15)
	_expect(not arm.visible and not _player.guarding, "松手后前臂放下")
	_player.global_position = Vector3(0, 0.03, -0.8)
	Input.action_press("sweep")
	await _frames(14)
	_expect(_player.active_touch.contact_body != ledge and _impacts.size() == 1, "贴地盲杖扫探无法得到高柜门的触觉信息")
	Input.action_release("sweep")
	Input.action_press("move_up")
	await _frames(26)
	_expect(_impacts.size() == 2 and _impacts[1] > 0.4 and _player.condition.tension > 0.05,
		"无防护碰撞有更重的冲击和短暂紧张")
	Input.action_release("move_up")
	_player.global_position = Vector3(0, 0.03, 0)
	_player.rotation.y = PI
	Input.action_press("upper_guard")
	Input.action_press("move_down")
	await _frames(75)
	_expect(_impacts.size() == 3 and _impacts[2] > 0.4, "倒退时不能用前臂挡住身后的障碍")
	Input.action_release("upper_guard")
	Input.action_release("move_down")
	_player.global_position = Vector3(0, 0.03, 0)
	await _frames(15)
	_player.set_shopping_bag(true)
	_key(KEY_G)
	_expect(_player.bag_in_hand() and _player.probe.visible and _last_touch.contains("按 H"),
		"提袋时保留盲杖，尝试读清单会说明怎样腾手")
	Input.action_press("upper_guard")
	Input.action_press("sweep")
	await _frames(5)
	_expect(not _player.guarding and _player._action_state == &"sweep", "手提袋子仍可扫探，暂时无法抬臂")
	Input.action_release("upper_guard")
	Input.action_release("sweep")
	_key(KEY_H)
	_player.set_shopping_bag(true)
	_expect(_player.bag_stowed and not _player.bag_in_hand(), "背包收好后手已空出，重复同步不会把袋子重新放回手里")
	_key(KEY_G)
	var open := InputEventAction.new()
	open.action = &"checklist_page"
	open.pressed = true
	get_window().push_input(open)
	_expect(not _player.probe.visible and _player.checklist_open(), "已收好购物袋就能打开清单")
	_key(KEY_H)
	_expect(_player.bag_stowed and _last_touch.contains("换回盲杖"), "拿清单时购物袋继续留在背包")
	_key(KEY_G)
	_key(KEY_H)
	_expect(_player.bag_in_hand(), "收回清单后可取出购物袋")
	_player.set_shopping_bag(false)
	_key(KEY_H)
	_expect(not _player.bag_in_hand() and not _player.bag_stowed, "交付后不能从背包再次取回同一物品")
	print("上身防护和手持物品验证通过 %d 项，失败 %d 项" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _box(at: Vector3, extent: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = extent
	collider.shape = shape
	body.position = at
	body.add_child(collider)
	add_child(body)
	return body

func _event(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	return event

func _key(code: Key) -> void:
	var event := _event(code)
	get_window().push_input(event)
	event.pressed = false
	get_window().push_input(event)

func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame

func _expect(ok: bool, what: String) -> void:
	if ok:
		_passed += 1
		print("通过 ", what)
	else:
		_failed += 1
		push_error("失败 " + what)
