extends Node3D

var _player: FirstPersonPlayer
var _passed := 0
var _failed := 0
var _finished := false
var _heard_foyer := false

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	_player = preload("res://scenes/player.tscn").instantiate() as FirstPersonPlayer
	add_child(_player)
	var level := Level23Builder.new()
	add_child(level)
	level.build()
	var outer := level.get_node("S23-GLASS-DOOR") as GlassDoor
	var inner := level.get_node("S23-AUTO-DOOR") as GlassDoor
	var handle := outer.to_global(Vector3(0, GlassDoor.KNOB_HEIGHT, 0.95))
	var outer_leaf := outer.get_node("GlassLeaf") as StaticBody3D
	var inner_leaf := inner.get_node("GlassLeaf") as StaticBody3D
	TlaEvents.level_completed.connect(_on_complete)
	TlaEvents.story_line.connect(_on_story)

	await _stand(Vector3(45.0, 0.03, 0.95), handle)
	_expect(_blocked_by(47.1, 48.9) == outer_leaf, "外门关着时实际挡住通道")
	_press_e()
	_expect(not outer._opened, "站远处按 E 无法推门")
	await _stand(Vector3(47.0, 0.03, 0.95), Vector3(46.0, 1.05, 0.95))
	_press_e()
	_expect(not outer._opened, "背对把手不能误开门")

	var blocker := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.12, 2.1, 0.55)
	collider.shape = box
	blocker.add_child(collider)
	blocker.position = Vector3(47.50, 1.05, 0.95)
	add_child(blocker)
	await _stand(Vector3(47.0, 0.03, 0.95), handle)
	_press_e()
	_expect(not outer._opened, "视线中有实体时，不能隔着墙按 E 推门")
	blocker.queue_free()
	await _frames(5)

	_press_e()
	await _frames(3)
	_expect(outer._opened and _blocked_by(47.1, 48.9) == null, "近处面向把手按 E 后实际可以通过")
	await _stand(Vector3(47.82, 0.03, 0.95), handle)
	_press_e()
	_expect(outer._opened, "有人在门缝时不能关外门")
	await _stand(Vector3(47.0, 0.03, 0.95), handle)
	_press_e()
	await _frames(3)
	_expect(not outer._opened and _blocked_by(47.1, 48.9) == outer_leaf, "退离门缝按 E 可以关上并恢复碰撞")
	TlaEvents.strike_hit.emit(handle + Vector3(-1.2, -1.0, 0.0), Vector3.UP, null, false)
	await _frames(3)
	_expect(outer._opened, "保留原先在把手前敲杖的开门办法")

	await _stand(Vector3(49.43, 0.03, 2.6), Vector3(52, 1.05, 2.6))
	await _frames(25)
	_expect(not inner._opened and _blocked_by(49.2, 51.0) == inner_leaf,
		"站在侧玻璃前不会触发感应门")

	await _stand(Vector3(49.43, 0.03, 0), Vector3(52, 1.05, 0))
	await _frames(26)
	_expect(inner._opened and inner_leaf.position.z > 2.3 and _blocked_by(49.2, 51.0) == null,
		"走近门道，感应门滑开并留出真实通道")
	await _stand(Vector3(50.42, 0.03, 0), Vector3(52, 1.05, 0))
	await _frames(65)
	_expect(inner._opened, "停在感应门道里超过关门时间，门仍开着")
	await _stand(Vector3(48.64, 0.03, 0), Vector3(52, 1.05, 0))
	await _frames(57)
	_expect(not inner._opened and inner_leaf.position.z > 0.02,
		"门道清空后，门开始滑回")
	await _stand(Vector3(49.33, 0.03, 0), Vector3(52, 1.05, 0))
	await _frames(26)
	_expect(inner._opened, "关门途中重新靠近，感应门重新打开")
	await _stand(Vector3(48.5, 0.03, 0), Vector3(52, 1.05, 0))
	await _frames(75)
	_expect(not inner._opened and is_zero_approx(inner_leaf.position.z)
		and _blocked_by(49.2, 51.0) == inner_leaf, "离开后门扇回原位，重新挡路")

	Input.action_press("move_up")
	for i in range(220):
		if _finished:
			break
		await get_tree().physics_frame
	Input.action_release("move_up")
	_expect(_finished and _heard_foyer, "用真实移动经过两道门，原门厅剧情和 2-3 出口仍生效")
	level.queue_free()
	await get_tree().process_frame
	print("[PASSAGE DOOR TEST] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _stand(at: Vector3, toward: Vector3) -> void:
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	var delta := toward - _player.head_camera.global_position
	_player.rotation.y = atan2(-delta.x, -delta.z)
	var pitch := atan2(delta.y, Vector2(delta.x, delta.z).length())
	_player.set("_pitch", pitch)
	_player.head_camera.rotation.x = pitch
	await _frames(4)

func _frames(count: int) -> void:
	for i in range(count):
		await get_tree().physics_frame

func _press_e() -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_E
	event.pressed = true
	get_window().push_input(event)
	var release := event.duplicate() as InputEventKey
	release.pressed = false
	get_window().push_input(release)

func _blocked_by(from_x: float, to_x: float) -> Object:
	var query := PhysicsRayQueryParameters3D.create(Vector3(from_x, 1.0, 0.0),
		Vector3(to_x, 1.0, 0.0), 1, [_player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query).get("collider")

func _on_complete(id: int, style: StringName) -> void:
	_finished = id == 8 and style == &"pane"

func _on_story(text: String, _seconds: float) -> void:
	if text == "门开着。冷气从里面漫出来。":
		_heard_foyer = true

func _expect(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		push_error("FAIL " + label)
