extends "res://tests/test_community_days.gd"

# 从家门开始，只用行走、过街和交互完成周六。--run 只在院外直道加速。
# --fall 走摊边绊倒，--aid 另去值班台。所有模式都在关镜头动效下测试。
var _lines: Array[String] = []
var _hits: Array[String] = []
var _run_open := false
var _touch := false

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var tree := get_tree()
	tree.node_added.connect(func(node: Node) -> void:
		if node is PauseMenu:
			node.visibility_changed.connect(func() -> void:
				if node.visible and node.is_open():
					print("窗口暂停，模拟玩家继续")
					node.call_deferred("close")
			)
	)
	if not OS.get_user_data_dir().replace("\\","/").contains("/.godot/seeing-v5-save-"):
		push_error("请使用项目 .godot/seeing-v5-save- 开头的隔离存档。")
		tree.quit(2)
		return
	_run_open = args.has("--run")
	_touch = args.has("--touch")
	TlaProgress.stable_camera = true
	TlaProgress.select(17)
	TlaProgress.enter_level(17, true, true)
	TlaEvents.story_line.connect(func(line: String, _duration: float) -> void: _lines.append(line))
	TlaEvents.impact_hit.connect(func(kind: String, _amount: float) -> void: _hits.append(kind))
	TlaEvents.level_completed.connect(func(id: int, _style: StringName) -> void: _wins.append(id))
	tree.current_scene = null
	tree.change_scene_to_file(MAIN)
	if not await _wait_for_day(17):
		tree.quit(1)
		return
	_key(KEY_E)
	_expect(_level._took_document, "拿到预约资料")
	await _walk([[16,12],[26.9,12],[29,12],[29,24],[26,24]])
	var start := _level.remaining
	if _run_open:
		await _run_straight()
	else:
		await _walk([[26,46]])
	print("直道耗时 %.2f 秒，剩余 %.2f 秒" % [start - _level.remaining, _level.remaining])
	await _street("west_z", -1.0)
	await _walk([[26,68]])
	if args.has("--reserve"):
		await _walk([[26,68.55],[33,68.55]])
		await _at_point("market_outdoor_stall")
		_expect(not _level._reserved and not _level._has_groceries, "询问外摊时不自动代选")
		await _at_point("market_outdoor_stall")
		_expect(_level._reserved and not _level._has_groceries, "约定三响后仍要入场取菜")
		await _walk([[26,68.55]])
	await _walk([[26,73],[25.35,73.4]])
	await _at_point("market_sign")
	print("到北门余时 %.2f 秒" % _level.remaining)
	await _walk([[26,74.5],[26,79.5]])
	if args.has("--fall"):
		# 先横穿两排摊架间的空隙，给脚尖留出真实起跑距离。
		await _walk([[26,79.2],[29.45,79.2]])
		_face(Vector2(29.45,81))
		Input.action_press("sprint")
		Input.action_press("move_up")
		var trip_peak := 0.0
		var start_at := _player.global_position
		for frame in 40:
			await _frames(1)
			trip_peak = maxf(trip_peak, _player.velocity.z)
			if _hits.has("trip"):
				break
		print("绊倒前起点 %s，峰值 %.2f 米每秒，落点 %s" % [start_at, trip_peak, _player.global_position])
		_expect(trip_peak > TlaConfig.perception.walk_speed * 1.04, "绊倒前实际跑起来")
		Input.action_release("sprint")
		Input.action_release("move_up")
		_expect(_hits.count("trip") == 1 and _player.visual_camera.transform == Transform3D.IDENTITY, "关动效后从摊边真实绊倒一次")
		await _frames(90)
		await _walk([[29.45,79.5],[26,79.5]])
		if args.has("--aid"):
			await _walk([[26,73],[27.4,73]])
			_face(Vector2(28.40,72.80))
			await _frames(6)
			_key(KEY_E)
			_expect(TlaProgress.market_care(17).is_empty(), "只听报价未扣费")
			_key(KEY_E)
			_expect(TlaProgress.market_care(17).get("fee") == 28, "确认求助一次")
			_key(KEY_E)
			_expect(TlaProgress.market_care(17).get("fee") == 28, "重复碰触值班台不重复扣费")
			await _walk([[26,73],[26,79.5]])
	await _walk([[26,83.5],[20.5,84],[20.9,85]])
	await _at_point("market_stall")
	if args.has("--reserve"):
		_expect(_level._has_groceries and not _level._reserved, "凭三响约定一次取货，并结束预留")
	else:
		await _at_point("market_stall")
	_expect(_level._has_groceries, "摊前询价并拿到食材")
	await _walk([[20.5,83.5],[26,83.5],[26,68],[26,65]])
	await _street("west_z", 1.0)
	await _walk([[26,24],[29,24],[51,24]])
	await _street("north_x", -1.0)
	await _walk([[78,24],[78,23.55],[80.26,23.55]])
	await _at_point("clinic_sign")
	await _walk([[80.25,22.15],[85,22.15],[96.85,22]])
	print("前台余时 %.2f 秒，实走 %.1f 米" % [_level.remaining, _travelled])
	await _at_point("clinic_desk")
	if not args.has("--fall"):
		_expect(_level.appointment_outcome == &"on_time", "按熟路走到前台不用改约")
	if _level._offered_reschedule:
		await _at_point("clinic_desk")
	_expect(not _level.appointment_outcome.is_empty(), "前台完成登记或改约")
	await _walk([[85,22],[78,22],[75.6,24],[71,24]])
	await _street("north_x", 1.0)
	await _walk([[29,24],[29,12],[26.9,12]])
	await _at_point("home_threshold")
	_expect(_walk_ok and _wins == [17] and _level._checkout_item.place == LifeItem.Place.DELIVERED, "带菜回家只结算一次")
	_measure_day()
	if _wins == [17]:
		for i in 900:
			var day := tree.get_first_node_in_group("life_levels") as NeighborhoodLevel
			if day != null and day.level_id == 18:
				break
			await tree.physics_frame
		var next := tree.get_first_node_in_group("life_levels") as NeighborhoodLevel
		_expect(next != null and next.level_id == 18 and not tree.paused, "已进下一天")
		var dialogue := " ".join(_lines)
		if args.has("--fall"):
			var fee := 28 if args.has("--aid") else 0
			_expect(TlaProgress.market_care(17).get("fee") == fee and dialogue.contains("账本" if fee else "妈妈问我"), "家人和费用衔接对应选择")
	if DisplayServer.get_name() == "headless":
		for i in 12:
			OS.delay_msec(16)
			await tree.process_frame
	print("完整周末实走通过 %d 项，失败 %d 项" % [_pass, _fail])
	tree.quit(0 if _fail == 0 else 1)

func _run_straight() -> void:
	var pad = get_tree().current_scene.get_node("TouchControls")
	_face(Vector2(26,46))
	if _touch:
		_stick(pad, true)
	else:
		Input.action_press("sprint")
		Input.action_press("move_up")
	var peak := 0.0
	for i in 510:
		await get_tree().physics_frame
		peak = maxf(peak, _player.velocity.z)
		if _player.global_position.z >= 45.4:
			break
	if _touch:
		_stick(pad, false)
	else:
		Input.action_release("move_up")
		Input.action_release("sprint")
	await _frames(5)
	print("加速峰值 %.2f 米每秒，触控 %s" % [peak,_touch])
	_expect(peak > TlaConfig.perception.walk_speed * 1.3 and absf(_player.global_position.z - 46.0) < 0.65, "加速跑完同一段路")

func _stick(pad: CanvasLayer, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 3
	event.position = pad.get("_stick_center") + Vector2.UP * float(pad.get("_stick_radius")) * 1.32
	event.pressed = pressed
	get_window().push_input(event, true)
