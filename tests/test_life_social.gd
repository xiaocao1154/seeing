extends Node3D

var _passed := 0
var _failed := 0
var _last_line := ""
var _last_touch := ""
var _escort_result: StringName = &""
var _player: FirstPersonPlayer

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	TlaEvents.story_line.connect(func(line: String, _seconds: float) -> void: _last_line = line)
	TlaEvents.tactile_feedback.connect(func(line: String) -> void: _last_touch = line)
	_player = (load("res://scenes/player.tscn") as PackedScene).instantiate() as FirstPersonPlayer
	add_child(_player)
	var level := Level31Builder.new()
	add_child(level)
	level.build()
	var guide := get_tree().get_first_node_in_group("crowd_walkers") as CrowdWalker
	guide.escort_ended.connect(func(reason: StringName) -> void: _escort_result = reason)
	_place(Vector3(8.3, 0.04, -3.9))
	await _frames(5)
	_key(KEY_F)
	_expect(not _last_line.contains("木墙"), "没摸过时不能用 F 看到地标信息")
	Input.action_press("trail")
	await _frames(6)
	_expect(level._remembered.has(&"community_wall"), "C 接触真实墙面后才记得地标")
	_key(KEY_F)
	_expect(_last_line.contains("居民区的长木墙") and not _last_line.contains("8.3"), "回想只显示已经确认的地标特征")
	Input.action_release("trail")
	_place(Vector3(9.0, 0.04, -2.5))
	await _frames(6)
	_place(Vector3(8.3, 0.04, -3.9))
	Input.action_press("trail")
	await _frames(6)
	_expect(_last_touch.contains("摸到了记住的长木墙"), "返程接触时能认出原地标")
	Input.action_release("trail")
	_place(guide.global_position - Vector3(1.25, -0.04, 0.0))
	await _frames(5)
	_key(KEY_E)
	_expect(not guide.is_escorting() and _last_line.contains("再按 E"), "问路时先征求同意")
	_key(KEY_E)
	_expect(guide.is_escorting(), "第二次 E 可接受陪同")
	var start := _player.global_position
	var guide_x := guide.global_position.x
	await _frames(17)
	_expect(guide.global_position.x > guide_x + 0.1 and _player.global_position.distance_to(start) < 0.03,
		"同一路线上领路人前进，玩家保持原地且仍能自主控制")
	_key(KEY_E)
	_expect(not guide.is_escorting() and _escort_result == &"declined", "陪同时可按 E 主动结束")
	_key(KEY_E)
	_key(KEY_E)
	_expect(guide.is_escorting(), "取消后仍可重新接受")
	_place(guide.global_position - Vector3(4.5, -0.04, 0.0))
	await _frames(5)
	_expect(not guide.is_escorting() and _escort_result == &"left", "玩家自行离开后陪同自然结束")
	_place(guide.global_position - Vector3(1.22, -0.04, 0.0))
	await _frames(5)
	_key(KEY_E)
	_key(KEY_E)
	var block := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.3, 1.0, 1.0)
	shape.shape = box
	block.position = guide.global_position + Vector3(0.48, 0.5, 0.0)
	block.add_child(shape)
	add_child(block)
	await _frames(24)
	_expect(not guide.is_escorting() and _escort_result == &"blocked", "陪同遇到物理阻挡会停下")
	block.queue_free()
	await block.tree_exited
	guide.set("_u", 0.92)
	await _frames(2)
	_place(guide.global_position - Vector3(1.2, -0.04, 0.0))
	await _frames(4)
	_key(KEY_E)
	_key(KEY_E)
	Input.action_press("move_up")
	await _frames(15)
	Input.action_release("move_up")
	await _frames(75)
	_expect(not guide.is_escorting() and _escort_result == &"arrived", "跟上领路人可走到路线末尾并自然结束")
	_expect(not level.completed and not level.confirmed_clinic, "陪同不会确认目的地或自动通关")
	print("生活交互检查通过 %d 项，失败 %d 项" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _place(at: Vector3) -> void:
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	_player.rotation.y = -PI * 0.5

func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	get_window().push_input(event)
	var release := event.duplicate() as InputEventKey
	release.pressed = false
	get_window().push_input(release)

func _frames(count: int) -> void:
	for i in range(count):
		await get_tree().physics_frame

func _expect(ok: bool, line: String) -> void:
	if ok:
		_passed += 1
		print("通过：", line)
	else:
		_failed += 1
		push_error("失败：" + line)
