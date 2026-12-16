extends Node

const MAIN := "res://scenes/main.tscn"

var _passed := 0
var _failed := 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var tree := get_tree()
	if DisplayServer.get_name() == "headless":
		tree.root.size = Vector2i(800, 500)
	# 让测试节点跨越实际重载。--level=14 走源码入口并跳过写玩家存档。
	tree.current_scene = null
	tree.change_scene_to_file(MAIN)
	var level := await _wait_for_level(0)
	if level == null:
		push_error("请加 -- --level=14")
		tree.quit(1)
		return
	var player := level.perception.player
	var previous_id := level.get_instance_id()
	await _physics_frames(12)
	_expect(player.global_position.distance_to(level.start) < 0.25 and not level._took_document,
		"实际开关在家中出生，任务从取资料开始")
	var hud := level.perception.hud
	_expect(not hud.show_goal_banner and hud._goal.text.contains("健康中心")
		and level.perception._thought_text.contains("右前方"), "开场任务信息留在记录，第一步由心声给出")

	var interact := InputEventKey.new()
	interact.physical_keycode = KEY_E
	interact.pressed = true
	get_window().push_input(interact)
	interact.pressed = false
	get_window().push_input(interact)
	_expect(level._took_document and level.remaining > 0.0, "真正从主入口进社区后，E 可从出生点取资料并计时")
	_place(player, Vector3(54.0, 0.07, 26.0))
	await _physics_frames(12)
	var safe := level._safe_position
	var car := level._vehicles[0]
	_place(player, Vector3(car.global_position.x, 0.06, car.global_position.z))
	await _physics_frames(14)
	_expect(player.global_position.distance_to(safe) < 0.35 and level._took_document and not level.completed,
		"车辆真实触发后退回刚才的人行道，资料和任务保留")

	if DisplayServer.get_name() != "headless":
		_place(player, Vector3(26.0, 0.06, 82.0))
		await _physics_frames(24)
		for i in range(3):
			player.perform_strike(i != 0)
			await _physics_frames(10)
		var start_usec := Time.get_ticks_usec()
		for index in range(90):
			await tree.process_frame
		var elapsed := float(Time.get_ticks_usec() - start_usec) / 1000000.0
		var fps := 90.0 / elapsed
		print("社区市场运行采样 %.1f FPS，Godot 静态内存 %.1f MiB，节点 %d" % [
			fps, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
		_expect(fps >= 25.0, "运行市场与回声后实际窗口保持可玩的帧率")

	var pause := tree.current_scene.get_node("PauseMenu") as PauseMenu
	pause.open()
	await tree.process_frame
	var focus := get_viewport().gui_get_focus_owner()
	_expect(focus is Button and (focus as Button).text.contains("继续")
		and get_viewport().get_visible_rect().encloses(focus.get_global_rect()), "暂停后能直接用键盘选择屏幕内的继续按钮")
	var restart: Button
	for node in pause.find_children("*", "Button", true, false):
		var button := node as Button
		if button.text == "重新开始社区任务":
			restart = button
			break
	_expect(restart != null and tree.paused, "实际暂停菜单里有重开社区任务")
	var time_at_pause := level.remaining
	await _physics_frames(18)
	_expect(is_equal_approx(level.remaining, time_at_pause), "暂停菜单冻结登记计时")
	if restart == null:
		tree.quit(1)
		return
	restart.pressed.emit()
	var restarted := await _wait_for_level(previous_id)
	_expect(restarted != null and not tree.paused and not restarted._took_document,
		"从暂停菜单重开回到出生状态，无残留暂停和旧任务")
	if restarted == null:
		tree.quit(1)
		return
	var restarted_id := restarted.get_instance_id()
	Engine.time_scale = 4.0
	TlaEvents.player_died.emit("测试社区恢复入口。", "fall")
	var revived := await _wait_for_level(restarted_id)
	Engine.time_scale = 1.0
	_expect(revived != null and not tree.paused
		and revived.perception.player.is_physics_processing(), "原死亡重载仍回到社区，玩家可以继续移动")
	print("社区会话检查通过 %d 项，失败 %d 项" % [_passed, _failed])
	tree.quit(0 if _failed == 0 else 1)

func _wait_for_level(previous_id: int) -> NeighborhoodLevel:
	var deadline := Time.get_ticks_msec() + 6000
	while Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		var level := get_tree().get_first_node_in_group("life_levels") as NeighborhoodLevel
		if is_instance_valid(level) and level.get_instance_id() != previous_id:
			return level
	return null

func _place(player: FirstPersonPlayer, at: Vector3) -> void:
	player.global_position = at
	player.velocity = Vector3.ZERO

func _physics_frames(count: int) -> void:
	for i in range(count):
		await get_tree().physics_frame

func _expect(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
		print("通过 ", message)
	else:
		_failed += 1
		push_error("失败 " + message)
