extends Node3D

const Homeward := preload("res://scripts/level_3_3_builder.gd")

var _player: FirstPersonPlayer
var _passed := 0
var _failed := 0
var _line := ""
var _touch_line := ""
var _won: Array[int] = []

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	TlaEvents.level_completed.connect(func(id: int, _kind: StringName) -> void: _won.append(id))
	TlaEvents.story_line.connect(func(text: String, _seconds: float) -> void: _line = text)
	TlaEvents.tactile_feedback.connect(func(text: String) -> void: _touch_line = text)
	_player = (load("res://scenes/player.tscn") as PackedScene).instantiate() as FirstPersonPlayer
	add_child(_player)
	var level := Homeward.new()
	add_child(level)
	level.build()
	_player.global_position = level.start
	await _frames(12)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var at_home := await _walk_to(Vector2(3.2, -0.49))
	await _interact_at(level.HOME)
	_expect(at_home and not level.completed and _line.contains("先把饭盒还了"), "实际家门会先提示归还饭盒")
	var at_rail := await _walk_to(Vector2(9.8, 3.48))
	_face(Vector2(11.0, 3.48))
	Input.action_press("trail")
	await _frames(10)
	Input.action_release("trail")
	_expect(at_rail and level._remembered.has(&"hall_rail"), "上层金属扶手可真实摸到并记住")
	var at_bottom := await _walk_to(Vector2(14.8, 3.48))
	_expect(at_bottom and _player.global_position.y < 0.16, "用连续移动沿实际台阶下楼")
	var at_neighbor := await _walk_to(Vector2(23.43, 2.35))
	await _interact_at(level.NEIGHBOR)
	_expect(at_neighbor and level.returned_container and _won.is_empty(), "真实 E 交还饭盒后保留回家任务")
	var at_ramp_foot := await _walk_to(Vector2(14.95, -3.56))
	_face(Vector2(13.65, -3.56))
	Input.action_press("trail")
	await _frames(10)
	Input.action_release("trail")
	_expect(at_ramp_foot and level._remembered.has(&"ramp_rail"), "回程能用 C 找到缓坡扶栏")
	var climbed := await _walk_to(Vector2(10.3, -3.56))
	_expect(climbed and _player.global_position.y > 0.62, "返程缓坡能靠连续输入走回上层")
	var remembered_rail := await _walk_to(Vector2(9.8, 3.48))
	_face(Vector2(11.0, 3.48))
	Input.action_press("trail")
	await _frames(10)
	Input.action_release("trail")
	_expect(remembered_rail and _touch_line.contains("记住的金属扶手"), "返程摸到同一扶手可以认出原地标")
	var returned := await _walk_to(Vector2(3.2, -0.49))
	await _interact_at(level.HOME)
	_expect(returned and level.completed and _won == [13], "回到同一把门后才完成 3-3")
	_expect(TlaProgress.next_level(12) == 13 and TlaProgress.next_level(13) == -1
		and not TlaProgress.LITE_ORDER.has(13), "主线接上新关，网页轻量关卡列表照常")
	level.queue_free()
	await level.tree_exited
	_player.queue_free()
	await _player.tree_exited
	await get_tree().process_frame
	print("归还饭盒检查通过 %d 项，失败 %d 项" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _walk_to(target: Vector2) -> bool:
	Input.action_press("move_up")
	for i in range(300):
		var at := _player.global_position
		if target.distance_to(Vector2(at.x, at.z)) < 0.18:
			Input.action_release("move_up")
			await _frames(12)
			return true
		_face(target)
		await get_tree().physics_frame
	Input.action_release("move_up")
	print("实际停在 ", _player.global_position, "，目标 ", target)
	return false

func _interact_at(point: Vector3) -> void:
	_face(Vector2(point.x, point.z))
	await _frames(6)
	var key := InputEventKey.new()
	key.keycode = KEY_E
	key.physical_keycode = KEY_E
	key.pressed = true
	get_window().push_input(key)
	var release := key.duplicate() as InputEventKey
	release.pressed = false
	get_window().push_input(release)

func _face(target: Vector2) -> void:
	var at := _player.global_position
	_player.rotation.y = atan2(at.x - target.x, at.z - target.y)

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
