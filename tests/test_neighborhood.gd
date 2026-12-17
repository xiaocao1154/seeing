extends Node3D

const Community := preload("res://scripts/community/neighborhood_level.gd")
const Layout := preload("res://scripts/community/neighborhood_layout.gd")

var _level: NeighborhoodLevel
var _player: FirstPersonPlayer
var _heard := ""
var _tactile_line := ""
var _task_won := false
var _pass := 0
var _fail := 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	TlaEvents.story_line.connect(func(text: String, _seconds: float) -> void: _heard = text)
	TlaEvents.tactile_feedback.connect(func(line: String) -> void: _tactile_line = line)
	TlaEvents.level_completed.connect(func(id: int, _style: StringName) -> void: _task_won = id == 16)
	_player = (load("res://scenes/player.tscn") as PackedScene).instantiate() as FirstPersonPlayer
	add_child(_player)
	_level = Community.new(16)
	add_child(_level)
	_level.build()
	_player.global_position = _level.start
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _frames(12)
	_test_geometry()
	await _district_interactions()
	await _check_community_choices()
	if not OS.get_cmdline_user_args().has("--district-only"):
		_player.global_position = _level.start
		_player.velocity = Vector3.ZERO
		await _frames(8)
		await _drive_main_task(OS.get_cmdline_user_args().has("--detour"))
	print("社区集成通过 %d 项，失败 %d 项" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)

func _test_geometry() -> void:
	var data := _level.layout.data
	var player_shape := (_player.get_node("CollisionShape3D") as CollisionShape3D).shape
	for route: Dictionary in data["routes"]:
		var path: Array = route["points"]
		var clear := true
		for i in range(path.size() - 1):
			var a := Layout.point(path[i], 0.95)
			var b := Layout.point(path[i + 1], 0.95)
			if not _clear_sweep(player_shape, a, b):
				print("步行路线受阻 ", route["id"], " ", a, " 到 ", b)
				clear = false
		_expect(clear, "%s 可用真实玩家碰撞体走通" % route["label"])
	var closed: Array = data["roadworks"]["closed_path"]
	var open := _clear_sweep(player_shape, Layout.point(closed[0], 0.95), Layout.point(closed[1], 0.95))
	_expect(open != bool(_level.layout.day.works), "施工原路有围挡" if _level.layout.day.works else "无施工时原路可直接通过")
	for building: Dictionary in data["buildings"]:
		if not building.get("interior", false):
			continue
		var rect := Layout.rectangle(building["rect"])
		var doors: Array = building.get("doors", [])
		if doors.is_empty():
			doors = [building["door"]]
		for door: Dictionary in doors:
			var axis := float(door["center"])
			var center := Vector3(rect.position.x, 0.95, axis)
			var inward := Vector3.RIGHT
			match door["side"]:
				"s":
					center = Vector3(axis, 0.95, rect.end.y)
					inward = Vector3.FORWARD
				"n":
					center = Vector3(axis, 0.95, rect.position.y)
					inward = Vector3.BACK
				"e":
					center = Vector3(rect.end.x, 0.95, axis)
					inward = Vector3.LEFT
			_expect(_clear_sweep(player_shape, center - inward * 1.2, center + inward * 1.2),
				"%s %s 门洞实际可穿过" % [building["label"], door["side"]])
	for node in get_tree().get_nodes_in_group("crowd_walkers"):
		var person := node as CrowdWalker
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.55, 1.8, 0.55)
		_expect(_clear_sweep(shape, person.travel_from + Vector3.UP * 0.96, person.travel_to + Vector3.UP * 0.96),
			"%s 全段不穿实体" % person.name)
	for car in _level._vehicles:
		var shape := BoxShape3D.new()
		shape.size = Vector3(4.3, 1.45, 1.92)
		var dir := (car.travel_to - car.travel_from).normalized()
		var facing := Basis(Vector3.UP, atan2(dir.x, dir.z) - PI * 0.5)
		_expect(_clear_sweep(shape, car.travel_from + Vector3.UP * 0.78, car.travel_to + Vector3.UP * 0.78, facing),
			"%s 完整车身不穿墙" % car.name)
	for path: Dictionary in data["tactile_paths"]:
		var checked := true
		var points: Array = path["points"]
		for i in range(points.size() - 1):
			checked = checked and _level.layout.is_tactile(Layout.point(points[i]).lerp(Layout.point(points[i + 1]), 0.5))
		_expect(checked, "%s 各段实际触点在盲道上" % path["id"])
	_expect(_level._crossings.size() == 4, "四个过街点均建立")
	for cross: Dictionary in _level._crossings.values():
		_expect(cross["cars"].size() == 1, "每个路口对应自己经过的车流")

func _district_interactions() -> void:
	_place(Vector3(24.7, 0.05, 83.5))
	_face(Vector2(28.8, 87.8))
	await _frames(70)
	_expect(_level.active_region()["id"] == "market_hall" and _level.perception.noise > 0.4, "真正进入室内摊区")
	if DisplayServer.get_name() != "headless":
		Input.action_press("listen")
		await _frames(22)
		_expect(AudioBus.current_space() == &"mall" and _level.perception.focused_sound_evidence() != "",
			"实际市场声源可以用 Q 聆听并应用室内混响")
		Input.action_release("listen")
	_key(KEY_G)
	_action(&"checklist_page")
	_expect(_player.checklist_open(), "真实社区中可打开随身盲文单")
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	get_window().push_input(press)
	var drag := InputEventMouseMotion.new()
	drag.relative = Vector2(149.0, 0.0)
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_window().push_input(drag)
	press.pressed = false
	get_window().push_input(press)
	_expect(_level.thought_text().contains("豆腐"), "摸过盲文才会在心声想起要买的食材")
	_key(KEY_G)
	_place(Vector3(21, 0.05, 85))
	await _at_point("market_stall")
	await _at_point("market_stall")
	_expect(_level._has_groceries, "市场支线用真实按键可接到食材")
	_place(Vector3(88.0, 0.05, 88))
	await _at_point("shop_counter")
	_expect(_level._has_parcel, "商业店铺能接到可选包裹")
	_place(Vector3(38.52, 0.05, 32.16))
	await _at_point("property_sign")
	_expect(_level._delivered_parcel and not _level._has_parcel, "物业能接收自己带来的包裹")
	_place(Vector3(31, 0.05, 12))
	_face(Vector2(50, 12))
	Input.action_press("move_up")
	Input.action_press("sprint")
	await _frames(120)
	Input.action_release("sprint")
	Input.action_release("move_up")
	_expect(_level.condition.fatigue > 0.10 and _level.condition.movement_scale() < 1.0,
		"在社区冲刺增加疲劳，稍微拖慢实际步速")
	_place(Vector3(119.0, 0.05, 42.9))
	_face(Vector2(119.0, 42.0))
	# 测试直接搬到公园，需要等上一位置的市场噪声衰减。
	await _frames(94)
	Input.action_press("trail")
	await _frames(12)
	Input.action_release("trail")
	_key(KEY_F)
	_expect(_level._remembered.has(&"park_bench") and _heard.contains("公园长椅"), "在公园 C 摸真实长椅，F 能回想")
	_key(KEY_E)
	if not _level.condition.seated_rest:
		print("公园座位：", _level._selected.get("hint", "无焦点"), " / ", _level.perception.noise, " / ", _heard)
	_expect(_level.condition.seated_rest, "公园长椅可以直接休息")
	var tiredness := _level.condition.fatigue
	await _frames(36)
	_expect(_level.condition.fatigue < tiredness, "在长椅坐下后实际恢复疲劳")
	_face(Vector2(119.0, 45.0))
	await _frames(4)
	_key(KEY_E)
	_expect(not _level.condition.seated_rest and _heard.contains("继续走"), "即使转身离开椅子朝向，仍可用 E 自行结束休息")
	_place(Vector3(106.7, 0.05, 69.8))
	await _at_point("bus_sign")
	_expect(_heard.contains("公交站"), "实际站牌可以用 E 摸读")
	_place(Vector3(33.0, 0.05, 68.55))
	await _at_point("market_outdoor_stall")
	_expect(_heard.contains("空筐"), "外街摊位可实际摸读")
	var npc := _level.get_node("market_push") as CrowdWalker
	_place(npc.global_position + Vector3(0.92, 0.04, 0))
	_face(Vector2(npc.global_position.x, npc.global_position.z))
	var calm := _level.condition.tension
	Input.action_press("move_up")
	await _frames(19)
	Input.action_release("move_up")
	_expect(_level._orientation.is_disoriented() and _heard.contains("你眼睛瞎呀"), "社区真实碰撞触发特殊推搡")
	_expect(_level.condition.tension > calm and _level.perception.interruption > 0.0
		and _level._checklist.remembered().contains("记不清"), "推搡会带来紧张、打断感知并短暂影响清单回想")
	for i in range(130):
		if _level.perception.interruption <= 0.0:
			break
		await get_tree().physics_frame
	_key(KEY_V)
	_expect(_level._orientation.guidance().contains("再按 V") or _level._orientation.guidance().contains("选好朝向后"),
		"注意力恢复后 V 可整理已有线索")
	_key(KEY_V)
	_expect(not _level._orientation.is_disoriented(), "自行确认方向后解除")

func _check_community_choices() -> void:
	_place(Vector3(20, 0.05, 12))
	_face(Vector2(24, 12))
	_tactile_line = ""
	Input.action_press("sweep")
	await _frames(30)
	Input.action_release("sweep")
	_expect(_tactile_line.contains("盲道"), "住宅里可用 X 扫到出门的真实盲道")

	var guide := _level.get_node("courtyard_local") as CrowdWalker
	_place(guide.global_position + Vector3(0.0, 0.05, -1.24))
	var guide_at := Vector2(guide.global_position.x, guide.global_position.z)
	_face(guide_at)
	await _frames(5)
	_key(KEY_E)
	_expect(_heard.contains("再按 E") and not guide.is_escorting(), "社区邻居先提出陪走邀请")
	_key(KEY_E)
	_expect(guide.is_escorting(), "再按 E 自愿接受陪同")
	await _frames(20)
	_expect(Vector2(guide.global_position.x, guide.global_position.z).distance_to(guide_at) > 0.05,
		"陪同者沿实际路径行走")
	_face(Vector2(guide.global_position.x, guide.global_position.z))
	await _frames(4)
	_key(KEY_E)
	_expect(not guide.is_escorting(), "朝陪同者按 E 可以随时结束")

	_place(Vector3(39.65, 0.05, 29.5))
	await _frames(6)
	_expect(not _level._orientation.is_disoriented(), "靠近窄巷但没有实际接触，不强行启动 V")
	await _at_point("works_notice")
	_expect(_level._orientation.is_disoriented() and _heard.contains("暂时封闭"), "窄巷实际遇到施工事件并可摸读告示")
	_key(KEY_V)
	_expect(_level._orientation.guidance().contains("施工告示"), "V 可使用刚摸读的施工线索")
	_place(Vector3(40.46, 0.05, 30.46))
	_face(Vector2(42, 30.46))
	Input.action_press("trail")
	await _frames(10)
	Input.action_release("trail")
	_key(KEY_F)
	_expect(_level._remembered.has(&"roadworks") and _level._orientation.guidance().contains("施工封栏"),
		"用 C 真正摸认施工封栏，F 回忆可补充 V 的实际线索")
	_action(&"reposition_cancel")
	_expect(not _level._orientation.guidance().contains("确认，再按 V"), "统一取消动作返回自由探索")
	var reached := true
	for point: Vector2 in [Vector2(37, 29.5), Vector2(37, 24), Vector2(46, 24), Vector2(46, 29.5), Vector2(50, 29.5)]:
		reached = await _walk_to(point) and reached
	_expect(reached, "无需完成 V 流程，也能实际步行绕过封栏")

func _drive_main_task(detour: bool, speed := 2.8, courtyard_stop := Callable()) -> void:
	Engine.time_scale = speed
	_player.rotation.y = -PI * 0.5
	await _frames(5)
	_key(KEY_E)
	_expect(_level._took_document and _level.remaining > 0.0, "面朝原本的出生朝向，按 E 能取资料并开始登记计时")
	var reached := true
	for target: Vector2 in [Vector2(16, 12), Vector2(20.9, 12.0), Vector2(27.5, 12.0), Vector2(29.0, 24.0)]:
		reached = await _walk_to(target) and reached
	if courtyard_stop.is_valid():
		await courtyard_stop.call()
	if detour:
		for target: Vector2 in [Vector2(26, 24), Vector2(26, 46)]:
			reached = await _walk_to(target) and reached
		reached = await _cross("west_z", -1.0) and reached
		for target: Vector2 in [Vector2(26, 68), Vector2(44, 68), Vector2(44, 88), Vector2(51, 88)]:
			reached = await _walk_to(target) and reached
		reached = await _cross("south_x", -1.0) and reached
		for target: Vector2 in [Vector2(74, 88), Vector2(74, 70), Vector2(101, 70), Vector2(101, 66)]:
			reached = await _walk_to(target) and reached
		reached = await _cross("east_z", 1.0) and reached
		for target: Vector2 in [Vector2(101, 41), Vector2(78, 41), Vector2(78, 23.55)]:
			reached = await _walk_to(target) and reached
	else:
		reached = await _walk_to(Vector2(51, 24)) and reached
		reached = await _cross("north_x", -1.0) and reached
		reached = await _walk_to(Vector2(78, 23.55)) and reached
	reached = await _walk_to(Vector2(80.26, 23.55)) and reached
	await _at_point("clinic_sign")
	_expect(_level._confirmed_sign, "读到健康中心门牌")
	for target: Vector2 in [Vector2(80.25, 22.15), Vector2(85.0, 22.15), Vector2(94.5, 22.0), Vector2(96.85, 22.0)]:
		reached = await _walk_to(target) and reached
	_expect(reached, "连续步行走通%s" % ("市场和公交绕行路线" if detour else "北侧直达路线"))
	var late := OS.get_cmdline_user_args().has("--late")
	if late:
		await _wait_for_closing()
		_expect(_level.remaining == 0.0 and _level._took_document, "实际倒计时结束后资料仍留在身上")
		await _at_point("clinic_desk")
		_expect(not _task_won and _heard.contains("确认"), "错过时段可以在原前台请求改约")
	await _at_point("clinic_desk")
	_expect(reached and _task_won and _level.completed, "连续步行过街、进室内、交资料完成任务")
	_expect(_level.appointment_outcome == (&"rescheduled" if late else &"on_time"), "按时办理和确认改约都能收尾")
	Engine.time_scale = 1.0

func _wait_for_closing() -> void:
	# 走得快时在前台等，保留任务实际的时间变化、提醒和过期处理。
	var limit := ceili(_level.remaining * Engine.physics_ticks_per_second / Engine.time_scale) + 10
	for i in range(limit):
		if _level.remaining <= 0.0:
			break
		await get_tree().physics_frame

func _cross(id: String, side: float) -> bool:
	var crossing: Dictionary = _level._crossings[id]
	var band: Rect2 = crossing["area"]
	var axis_x: bool = crossing["axis_x"]
	var direction := Vector2.RIGHT if axis_x else Vector2.DOWN
	var center := band.get_center()
	var curb := (band.size.x if axis_x else band.size.y) * 0.5
	var button := center + direction * side * (curb + 1.15) + direction.orthogonal() * 0.82
	var approach := button + direction * side
	var reached := await _walk_to(approach)
	_face(button)
	await _frames(5)
	_key(KEY_E)
	for i in range(220):
		if int(crossing["state"]) == 2:
			break
		await get_tree().physics_frame
	var open := int(crossing["state"]) == 2
	_expect(open, "%s 等实际车流退出横道" % id)
	reached = await _walk_to(center + direction * side * (curb + 2.15)) and reached
	reached = await _walk_to(center - direction * side * (curb + 2.1)) and reached
	return reached and open

func _clear_sweep(shape: Shape3D, a: Vector3, b: Vector3, facing := Basis.IDENTITY) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(facing, a)
	query.collision_mask = 1
	query.exclude = [_player.get_rid()]
	var world := get_world_3d().direct_space_state
	if not world.intersect_shape(query, 1).is_empty():
		return false
	query.motion = b - a
	var limits := world.cast_motion(query)
	return limits.size() == 2 and limits[0] > 0.995

func _walk_to(target: Vector2) -> bool:
	# 公交站前直路有 27 米，按正常步速走完已超过旧脚本写死的 490 帧。
	var origin := _player.global_position
	var distance := Vector2(origin.x, origin.z).distance_to(target)
	var seconds := 2.0 + distance / (TlaConfig.perception.walk_speed * 0.7)
	var limit := maxi(490, ceili(seconds * Engine.physics_ticks_per_second / Engine.time_scale))
	for i in range(limit):
		var at := _player.global_position
		if Vector2(at.x, at.z).distance_to(target) < 0.29:
			Input.action_release("move_up")
			await _frames(5)
			return true
		# 桌面切换焦点可以清空模拟键。每帧维持按住，仍由玩家物理处理移动。
		Input.action_press("move_up")
		_face(target)
		await get_tree().physics_frame
	Input.action_release("move_up")
	var obstacle := _player.get_slide_collision(0).get_collider() if _player.get_slide_collision_count() > 0 else null
	print("角色停在 ", _player.global_position, " 计划到 ", target, " 碰撞 ", obstacle)
	return false

func _at_point(id: String) -> void:
	_face(Layout.coord(_level.points[id]["position"]))
	await _frames(5)
	_key(KEY_E)

func _place(at: Vector3) -> void:
	_player.global_position = at
	_player.velocity = Vector3.ZERO

func _face(at: Vector2) -> void:
	var position := _player.global_position
	_player.rotation.y = atan2(position.x - at.x, position.z - at.y)

func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	get_window().push_input(event)
	var released := event.duplicate() as InputEventKey
	released.pressed = false
	get_window().push_input(released)

func _action(name: StringName) -> void:
	var event := InputEventAction.new()
	event.action = name
	event.pressed = true
	get_window().push_input(event)
	event.pressed = false
	get_window().push_input(event)

func _frames(count: int) -> void:
	for i in range(count):
		await get_tree().physics_frame

func _expect(ok: bool, what: String) -> void:
	if ok:
		_pass += 1
		print("通过 ", what)
	else:
		_fail += 1
		push_error("失败 " + what)
