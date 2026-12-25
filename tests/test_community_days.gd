extends "res://tests/test_neighborhood.gd"

# 跟真实主场景跨关。测试只调整朝向并模拟按键，所有路段都由玩家碰撞体走过去。
const MAIN := "res://scenes/main.tscn"
var _wins: Array[int] = []
var _walk_ok := true
var _market_first := false
var _from := Vector3.INF
var _travelled := 0.0
var _biggest_step := 0.0

func _physics_process(_delta: float) -> void:
	if _from == Vector3.INF or not is_instance_valid(_player):
		return
	var at := _player.global_position
	var step := Vector2(_from.x - at.x, _from.z - at.z).length()
	_travelled += step
	_biggest_step = maxf(_biggest_step, step)
	_from = at

func _measure_day() -> void:
	_expect(_biggest_step < 0.6 and _travelled > 10.0, "从出生到交付连续走完，没有传送或碰撞退回")
	print("第 %d 关地面路程 %.2f 米，最大单步 %.3f 米" % [_level.level_id, _travelled, _biggest_step])
	_from = Vector3.INF

func _run() -> void:
	var id := 17
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--level="):
			id = int(arg.substr(8))
	_market_first = args.has("--market-first")
	# 无参数时兼容项目跑批工具的隔离目录，禁止在玩家自己的存档里自动通关。
	if not TlaDeveloper.sandboxed() and not OS.get_user_data_dir().replace("\\", "/").contains("/.godot/"):
		push_error("请使用 -- --level=17 指定测试关卡，或先隔离存档目录。")
		get_tree().quit(2)
		return
	TlaProgress.selected_level = id
	if id == 20:
		TlaProgress.meal_seat = int(args.has("--books"))
	TlaEvents.story_line.connect(func(line: String, _seconds: float) -> void: _heard = line)
	TlaEvents.tactile_feedback.connect(func(line: String) -> void: _tactile_line = line)
	TlaEvents.level_completed.connect(func(won: int, _style: StringName) -> void:
		_wins.append(won)
		_task_won = won == _level.level_id)
	var tree := get_tree()
	tree.current_scene = null
	tree.change_scene_to_file(MAIN)
	var speed := 1.0 if args.has("--normal") else 2.8
	Engine.time_scale = speed
	if await _wait_for_day(id):
		match id:
			14, 16:
				var visit := _works_visit if id == 16 and args.has("--works-visit") else Callable()
				await _drive_main_task(args.has("--detour"), speed, visit)
			15, 17:
				await _errands(id)
			18:
				await _delivery(true)
				var before := _level._trip_meters
				_measure_day()
				if _task_won and await _wait_for_day(19):
					await _delivery(false)
					var after := _level._trip_meters
					_expect(before > after + 8.0 and _wins == [18, 19], "修整后同一趟明显缩短，两次都靠自身行动完成")
					print("同一条路实走 %.2f 米 → %.2f 米" % [before, after])
			19:
				await _delivery(false)
			20:
				await _sunday(args.has("--books"))
			_:
				_expect(false, "请选择社区情境 14 至 20")
		if _task_won:
			_measure_day()
			Engine.time_scale = speed
			for i in range(500):
				if is_instance_valid(tree.current_scene) and tree.current_scene.scene_file_path == "res://scenes/main_menu.tscn":
					break
				await tree.process_frame
			_expect(is_instance_valid(tree.current_scene) and tree.current_scene.scene_file_path == "res://scenes/main_menu.tscn"
				and not tree.paused and TlaProgress.resume_level == 0, "办完后回主菜单，清除本趟续玩状态")
	Engine.time_scale = 1.0
	# 固定帧率会在极短的墙钟时间里跑完整段淡出。切回菜单后让混音线程
	# 处理掉关卡最后一声敲击的释放请求，再检查退出时是否仍有资源占用。
	if DisplayServer.get_name() == "headless" and _task_won:
		for i in 15:
			OS.delay_msec(16)
			await tree.process_frame
	_expect(_wins == ([18, 19] if id == 18 else [id]), "每个应完成的情境只触发一次通关")
	print("社区实走 %d，先赶集 %s，通过 %d 项，失败 %d 项" % [id, _market_first, _pass, _fail])
	tree.quit(0 if _fail == 0 else 1)

func _wait_for_day(id: int) -> bool:
	for i in range(500):
		await get_tree().process_frame
		var day := get_tree().get_first_node_in_group("life_levels") as NeighborhoodLevel
		if day == null or day.level_id != id:
			continue
		_level = day
		_player = day.perception.player
		_task_won = false
		_travelled = 0.0
		_biggest_step = 0.0
		_from = _player.global_position
		await _frames(24)
		_expect(_player.global_position.distance_to(day.start) < 0.3 and not day.completed,
			"第 %d 关从主场景正常出生" % id)
		_test_geometry()
		_expect(day.points.has("works_notice") == day.layout.day.works, "现场施工告示与当天状态一致")
		return true
	_expect(false, "未能从主场景进入第 %d 关" % id)
	return false

func _walk(points: Array) -> void:
	for p: Array in points:
		if not _walk_ok:
			return
		if not await _walk_to(Layout.coord(p)):
			_walk_ok = false
			_expect(false, "中途受阻，无法抵达 %s" % [p])

func _street(id: String, side: float) -> void:
	if _walk_ok:
		_walk_ok = await _cross(id, side)
		_expect(_walk_ok and _level._incident_left == 0.0, "经 %s 正常过街，无碰撞退回" % id)

func _knock_after_rest(key: Key) -> void:
	# 连敲保护使用真实毫秒。无窗口加速不能跳过这段等待。
	while Time.get_ticks_msec() <= _player._next_strike_msec:
		await get_tree().process_frame
	_key(key)

func _sunday(books: bool) -> void:
	var story := _level._meal
	var table := "tea_books" if books else "tea_window"
	var other := "tea_window" if books else "tea_books"
	_expect(story.target_id == table and -_player.global_basis.z.z > 0.94, "出生时面对入口，座位跟随本次布置")
	_key(KEY_K)
	await _frames(70)
	_expect(story.knocks_heard == 0, "在户外敲，屋内不会隔墙回答")
	await _walk([[37,32.9],[37.4,33.1]])
	await _at_point("property_sign")
	_expect(_heard.contains("桌号"), "门牌说明现场只有投影桌号")
	await _walk([[37,35.8]])
	if books:
		var host := _level.get_node("host") as CrowdWalker
		await _walk([[host.global_position.x,36.9]])
		_face(Vector2(host.global_position.x, host.global_position.z))
		await _frames(2)
		_key(KEY_E)
		_expect(_heard.contains("书架"), "志愿者知道目前是哪桌")
		await _walk([[37,36.9]])
	else:
		await _knock_after_rest(KEY_K)
		await _frames(74)
		_expect(story.knocks_heard == 2, "在厅内重敲一声，婆婆只回两声")
	await _walk([[37,39],[39.8 if books else 34.2,39]])
	await _at_point(other)
	_expect(not _task_won and not story.recognized and _heard.contains("一个布结"), "摸错桌不结算，仍可去另一侧")
	await _walk([[37,39],[34.05 if books else 39.95,39]])
	if books:
		_face(Layout.coord(_level.points[table].position))
		Input.action_press("trail")
		await _frames(12)
		Input.action_release("trail")
	else:
		await _at_point(table)
	_expect(story.recognized and not _task_won, "触碰两个布结后玩家仍可自己选")
	if books:
		await _at_point(table)
	else:
		await _knock_after_rest(KEY_J)
		await _frames(40)
		_expect(not _task_won, "不限制节奏，等下一拍")
		await _knock_after_rest(KEY_J)
		await _frames(38)
		_expect(story.knocks_heard == 3, "两声之后婆婆接了一长声")
	_expect(_walk_ok and _task_won and story.ending == ("soup" if books else "rhythm"), "聚餐按玩家的选法收尾")

func _works_visit() -> void:
	await _walk([[37,24],[37,29.5],[39.6,29.5]])
	_expect(not _level._orientation.is_disoriented(), "未摸到围挡或告示前不泄露施工位置")
	await _at_point("works_notice")
	_key(KEY_V)
	_expect(_level._orientation.guidance().contains("施工告示"), "可以根据摸读的告示重新判断路线")
	await _walk([[39.65,30.46],[40.46,30.46]])
	_face(Vector2(42,30.46))
	Input.action_press("trail")
	await _frames(16)
	Input.action_release("trail")
	_key(KEY_F)
	var memory: Dictionary = _level._remembered.get(&"roadworks", {})
	_expect(memory.get("temporary", false) and memory.get("source", "") == "触摸"
		and _level._orientation.guidance().contains("施工封栏"), "封栏被记为摸认过的临时地标")
	_action(&"reposition_cancel")
	await _walk([[37,29.5],[37,24],[46,24],[46,29.5],[50,29.5],[50,24]])
	_expect(_walk_ok and _level._took_document, "暂放重新定位后仍可沿绕行盲道去登记")

func _delivery(before: bool) -> void:
	_expect(_level.layout.is_tactile(Vector3(41.5, 0, 29.5)) != before, "修整后才有贯通巷子的新盲道")
	if before:
		await _walk([[39.5,29.5]])
		_expect(not _level._works_seen and not _level.information().contains("绕行"), "到近旁还不预告绕行")
		if OS.get_cmdline_user_args().has("--touch-first"):
			await _walk([[39.65,30.46],[40.46,30.46]])
			_face(Vector2(42,30.46))
			Input.action_press("trail")
			await _frames(16)
			Input.action_release("trail")
			_expect(_level._works_seen and _heard.contains("硬栏") and not _heard.contains("绕")
				and not _heard.contains("封闭"), "先碰横栏，不替玩家读告示或指定绕路")
			_key(KEY_V)
			_expect(_level._orientation.guidance().contains("施工封栏")
				and not _level._orientation.guidance().contains("施工告示"), "V 只回顾已触到的封栏")
			_key(KEY_F)
			_expect(_heard.contains("绕行"), "不读告示也可主动回想绕路办法")
			await _walk([[39.5,29.5]])
		await _at_point("works_notice")
		_expect(_level._orientation.is_disoriented() and _heard.contains("暂时封闭"), "读到封栏前的告示")
		_expect(_level._orientation.guidance().contains("告示"), "核对后不再把已知的封闭说成猜测")
		await _walk([[37,29.5],[37,24],[46,24],[46,29.5]])
	else:
		await _walk([[40,29.5]])
		_expect(not _level._rail_recognized, "走近扶手不算摸到")
		_face(Vector2(40,30.28))
		Input.action_press("trail")
		await _frames(10)
		Input.action_release("trail")
		_expect(_level._rail_recognized and _heard.contains("顺着巷子"), "摸到纵向扶手才回应前一天的横栏")
		_key(KEY_F)
		_expect(_level._remembered.has(&"new_lane_rail") and _heard.contains("新装的扶手"), "修整后的扶手可以摸认和回想")
	await _walk([[50,29.5]])
	_expect(_level._rack_beats == 2, "两天经过同一处均只触发两次木架敲击")
	_expect(not _level.information().contains("绕行"), "到了东口不再让人退回去绕路")
	await _at_point("lunch_drop")
	_expect(_heard.contains("隔一条巷子"), "两次交付都回到老周说的距离")
	_expect(_walk_ok and _task_won and _level.completed, "不要求整理方向就能送到同一个饭盒架")

func _errands(id: int) -> void:
	if id == 17:
		_key(KEY_E)
		_expect(_level._took_document and _level.remaining > 0.0, "出生后按 E 取资料开始计时")
	else:
		_expect(not _level._took_document and _level.remaining == 0.0, "仅买菜的日子没有登记计时")
	await _walk([[16,12],[26.9,12]])
	await _at_point("home_threshold")
	_expect(not _task_won and not _level.completed and _heard.contains("市场"), "出门时没有食材，摸家门只能问路")
	await _walk([[29,12],[29,24]])
	if id == 17 and not _market_first:
		await _clinic(false)
	await _market(id == 15 or _market_first)
	if id == 17 and _market_first:
		await _walk([[37,24],[37,33.5]])
		await _at_point("property_sign")
		_expect(_level._delivered_parcel and not _level._has_parcel and _level._has_groceries
			and not _task_won, "把包裹交给物业，保留自己的食材和未办完的登记")
		await _walk([[37,24],[29,24],[29,12],[26.9,12]])
		await _at_point("home_threshold")
		_expect(not _task_won and _heard.contains("登记") and _player.bag_in_hand(), "带菜先回家仍会提醒登记，不会没收购物袋")
		await _walk([[29,12],[29,24]])
		await _clinic(true)
	await _walk([[29,12],[26.9,12]])
	await _at_point("home_threshold")
	var item := _level._checkout_item
	_expect(_walk_ok and _task_won and _level.completed and item != null and item.place == LifeItem.Place.DELIVERED,
		"完成必办事项后，在家门口交付食材")
	_expect(not _player.bag_in_hand() and not _player.bag_stowed, "交付后手上和背包都没有多余购物袋")

func _clinic(wait_late: bool) -> void:
	await _walk([[51,24]])
	await _street("north_x", -1.0)
	await _walk([[78,24],[78,34.5]])
	var visitor := _level.get_node("clinic_local") as CrowdWalker
	for i in range(ceili(12 * Engine.physics_ticks_per_second / Engine.time_scale)):
		if absf(visitor.global_position.z - _player.global_position.z) < 0.36:
			break
		await get_tree().physics_frame
	_face(Vector2(visitor.global_position.x, visitor.global_position.z))
	await _frames(2)
	_key(KEY_E)
	_expect(_level._directions.get("target") == "clinic_sign" and not _level._directions.verified
		and _heard.contains("宽门"), "问路得知入口，仍须自己核实")
	_key(KEY_E)
	_expect(_heard.contains("短柱") and not _level._confirmed_sign, "追问得到触觉线索，不能代替读牌")
	_key(KEY_F)
	_expect(_tactile_line.contains("访客"), "核实前回忆能区分消息来源")
	await _walk([[78,23.55],[80.26,23.55]])
	await _at_point("clinic_sign")
	_key(KEY_F)
	_expect(_level._confirmed_sign and _level._directions.get("verified", false)
		and _tactile_line.contains("健康中心门牌"), "真摸到门牌后变为现场核实")
	await _walk([[80.25,22.15],[85,22.15],[96.85,22]])
	if wait_late:
		await _wait_for_closing()
		await _at_point("clinic_desk")
		_expect(_level._offered_reschedule and _level._took_document and not _task_won, "错过时段后可改期且保留资料")
	await _at_point("clinic_desk")
	var expected := &"rescheduled" if wait_late else &"on_time"
	_expect(_level.appointment_outcome == expected and not _task_won, "登记结束后星期六仍需回家")
	await _at_point("clinic_desk")
	_expect(_level.appointment_outcome == expected and not _task_won, "重复按 E 不会重复计罚或提前完成")
	await _walk([[85,22],[78,22],[75.6,20.5]])
	_face(Vector2(75.6,19.4))
	await _frames(5)
	_key(KEY_E)
	await _frames(20)
	_expect(_level.condition.seated_rest and _level.appointment_outcome == expected, "在健康中心门外坐下休息，不会撤销登记")
	await _walk([[75.6,24],[71,24]])
	_expect(not _level.condition.seated_rest, "重新移动自动起身")
	await _street("north_x", 1.0)
	await _walk([[29,24]])

func _market(exchange: bool) -> void:
	await _walk([[26,24],[26,46]])
	await _street("west_z", -1.0)
	await _walk([[26,68]])
	if _market_first:
		await _walk([[6,68]])
		Input.action_press("sprint")
		await _walk([[6,79.5],[7.45,80.9]])
		Input.action_release("sprint")
		_face(Vector2(7.45,82))
		await _frames(5)
		_key(KEY_E)
		var fatigue := _level.condition.fatigue
		await _frames(32)
		_expect(_level.active_region().get("id") == "market_rest" and _level.condition.seated_rest
			and _level.condition.fatigue < fatigue, "市场西门树荫比主街安静，靠近长椅能坐下恢复疲劳")
		_key(KEY_E)
		_expect(not _level.condition.seated_rest, "在西门休息后可主动起身")
		await _walk([[6,80.9],[6,86],[8.8,86.5]])
		await _at_point("market_west_sign")
		_expect(_heard.contains("西门"), "从市场安静入口读牌")
		await _walk([[13,86],[20.5,86]])
	else:
		await _walk([[26,73],[25.35,73.4]])
		await _at_point("market_sign")
		_expect(_heard.contains("遮棚"), "市场入口先提示头顶风险")
		await _walk([[26,74.5],[26,75.5],[28.7,75.5]])
		await _canopy()
		await _walk([[26,75.5],[26,83.5],[20.5,84]])
	_expect(_level.active_region()["id"] == "market_hall" and _level.perception.noise > 0.55, "赶集日内场噪声生效")
	if exchange:
		await _walk([[20.65,83.7]])
		await _at_point("alternate_goods")
		_expect(_level._wrong_goods and not _level._has_groceries and _player.bag_in_hand(), "买错干货能发现品类不符")
	var bag := _level._checkout_item
	if _level.level_id == 15:
		await _leave_dry_goods(bag)
	await _walk([[20.9,85]])
	await _at_point("market_stall")
	if exchange:
		_expect(_level._checkout_item == bag and not _level._wrong_goods, "免费换购沿用原袋，没有复制物品")
	else:
		_expect(_level._buying and not _player.bag_in_hand(), "询价不会直接买入")
		await _at_point("market_stall")
		bag = _level._checkout_item
	_expect(_level._has_groceries and _player.bag_in_hand() and bag != null and bag.category == &"groceries",
		"手上拿的是清单所需的食品")
	_key(KEY_G)
	_expect(_player.probe.visible and not _player.checklist_open() and _tactile_line.contains("收进背包"), "提袋时保留盲杖，读单有腾手提示")
	_key(KEY_H)
	_key(KEY_G)
	_action(&"checklist_page")
	_expect(_player.bag_stowed and _player.checklist_open(), "收好购物袋后可打开盲文清单")
	_read_rows()
	var remembered := _level.thought_text()
	_expect(remembered.contains("豆腐") and remembered.contains("叶菜"), "清单逐行摸读后，心声记得两样食材")
	_key(KEY_G)
	await _walk([[21,89.9]])
	await _at_point("market_pickup")
	_expect(bag != null and bag.place == LifeItem.Place.ON_TABLE and not _player.bag_stowed, "安全暂放交还空手状态")
	await _at_point("market_pickup")
	_expect(bag != null and bag == _level._checkout_item and bag.place == LifeItem.Place.CARRIED
		and _player.bag_in_hand() and not _task_won, "拿回原物品，买菜后仍需回家")
	await _walk([[26,89.9],[26,68]])
	if _market_first:
		await _walk([[44,68],[44,88],[51,88]])
		await _street("south_x", -1.0)
		await _walk([[74,88],[87.8,88]])
		await _at_point("shop_counter")
		_expect(_level._has_parcel and _level._checkout_item == bag and _player.bag_in_hand(),
			"沿街店取到邻居包裹，不会顶掉手里的购物袋")
		await _walk([[74,88],[71,88]])
		await _street("south_x", 1.0)
		if OS.get_cmdline_user_args().has("--underpass"):
			await _walk([[44,88],[44,76],[51.8,76],[51.35,74.25]])
			await _at_point("south_rail")
			_expect(_heard.contains("两道横纹"), "市场侧扶手有两道横纹")
			await _walk([[50.9,70],[50.9,63],[50.9,59]])
			_expect(_player.global_position.y < -0.95 and _level.active_region().id == "underpass"
				and not _level.layout.on_road(_player.global_position) and not _level.layout.is_tactile(_player.global_position),
				"下坡进入没有盲道的地道，未踩入车道")
			_face(Vector2(50.9, 50))
			Input.action_press("trail")
			await _frames(16)
			print("地道摸探 ", _player.global_position, " ", _player.active_touch.contact_body, " ", _level._touching_landmark)
			_expect(_level._touching_landmark == &"passage_rail", "手能沿实际栏杆摸索")
			await _walk([[50.9,56]])
			_expect(_level._touching_landmark == &"rail_button", "沿扶手从栏杆摸到真实凸点")
			Input.action_release("trail")
			await _at_point("rail_button")
			_expect(_heard.contains("物业侧出口"), "地道中段可按按钮确认另一端")
			await _walk([[51.35,49],[51.35,37.65]])
			await _at_point("north_rail")
			_expect(_level._crossed_passage and _heard.contains("一道横纹") and _player.global_position.y > -0.1,
				"上坡到物业侧，一道横纹可核实")
			await _walk([[51.8,33],[51.8,29.5],[50,29.5],[50,24]])
			return
		await _walk([[44,88],[44,68],[26,68]])
	await _walk([[26,65]])
	await _street("west_z", 1.0)
	await _walk([[26,24],[29,24]])

func _leave_dry_goods(bag: LifeItem) -> void:
	if bag == null:
		_expect(false, "没有拿到需要暂放的干货")
		return
	await _walk([[21,89.9]])
	await _at_point("market_pickup")
	_expect(bag.place == LifeItem.Place.ON_TABLE and not _player.bag_in_hand()
		and _heard.contains(bag.identity), "暂放干货时说的是实际品类")
	await _walk([[20.9,83.7]])
	await _at_point("alternate_goods")
	_expect(_heard.contains("暂放台") and not _player.bag_in_hand(), "回干货摊不会生成新袋子，还能得知原袋去处")
	await _walk([[20.9,85]])
	await _at_point("market_stall")
	_expect(_level._wrong_goods and _heard.contains("暂放台"), "商品不在手上时不能空手换货")
	await _walk([[20.9,84],[26,84],[26,65]])
	await _street("west_z", 1.0)
	await _walk([[26,24],[29,24],[29,12],[26.9,12]])
	await _at_point("home_threshold")
	_expect(not _task_won and _heard.contains("暂放台") and _level.information().contains("暂放台"),
		"空手回家和回想任务都能知道该先取回原袋")
	await _walk([[29,12],[29,24],[26,24],[26,46]])
	await _street("west_z", -1.0)
	await _walk([[26,68],[26,89.9],[21,89.9]])
	await _at_point("market_pickup")
	_expect(_player.bag_in_hand() and _level._checkout_item == bag and bag.category == &"dried"
		and _heard.contains(bag.identity),
		"跨街往返后取回同一袋干货")

func _read_rows() -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	get_window().push_input(press)
	for offset: Vector2 in [Vector2(170,0), Vector2(-170,48), Vector2(170,0)]:
		var drag := InputEventMouseMotion.new()
		drag.relative = offset
		drag.button_mask = MOUSE_BUTTON_MASK_LEFT
		get_window().push_input(drag)
	press.pressed = false
	get_window().push_input(press)

func _canopy() -> void:
	_face(Vector2(28.7,76.9))
	_tactile_line = ""
	Input.action_press("upper_guard")
	Input.action_press("move_up")
	await _frames(ceili(1.4 * Engine.physics_ticks_per_second / Engine.time_scale))
	Input.action_release("move_up")
	Input.action_release("upper_guard")
	_expect(_level._warned_awning and _tactile_line.contains("前臂") and _player.global_position.z < 76.9,
		"听到提醒后可以让前臂先碰到遮棚，仍须自行绕开")
	await _frames(5)
