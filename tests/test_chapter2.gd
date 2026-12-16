extends Node3D

# 第二章（2-1 / 2-2 / 2-3 / 断头）自动化验收。
#
# 只做无窗口的断言测试：不加窗口、不出声、不影响正在玩的人。
# 用 `--headless res://tests/test_chapter2.tscn` 跑。
#
# 检查的是"这关能不能玩通"，不是"画得好不好看"：
#   · 障碍真的挡路吗（碰撞体在不在、尺寸对不对）
#   · 玻璃真的挡人、真的打不开吗（能不能从缝里溜进去）
#   · 把手敲一下真的会开门吗
#   · 静音车会不会一出生就把玩家撞死（踩过的坑，写进回归）
#   · 断头关的四句台词是不是一句不少

var _lines: Array = []
var _passed: int = 0
var _failed: int = 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	TlaEvents.story_line.connect(func(t: String, _d: float) -> void: _lines.append(t))
	await _test_level21()
	await _test_level22()
	await _test_level23()
	await _test_level24()
	await _test_deadend()
	await _test_blockade()
	await _test_level25()
	await _test_pause()
	await _test_player_scale()
	await _test_realism()
	_finish()

# 回归：眼高必须是一个成年人的高度。
# 之前 _update_camera 里写 head_camera.position.y = bob，把 1.65 覆盖成 0，
# 整个人变成贴地滑行的相机——表现为"每一关都变小了"，而且很难一眼看出是这一行。
func _test_player_scale() -> void:
	var player := load("res://scenes/player.tscn").instantiate() as FirstPersonPlayer
	add_child(player)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var h: float = player.head_camera.position.y
	if h > 1.55 and h < 1.85:
		_ok("眼高正常（%.2fm）" % h)
	else:
		_fail("眼高异常：%.2fm（应该 1.65 左右，0 就是贴地相机）" % h)
	player.queue_free()

# ---------------------------------------------------------------- 2-1

func _test_level21() -> void:
	var level := Level21Builder.new()
	add_child(level)
	level.build()
	await get_tree().process_frame

	# 盲道必须是"常亮"的：摘掉 RevealTarget、线框直接给亮度。
	var path := level.get_node_or_null("S21-BLIND-PATH") as StaticBody3D
	if path != null:
		_ok("2-1 盲道存在")
	else:
		_fail("2-1 盲道缺失")
		_flush(level)
		return
	if path.get_node_or_null("RevealTarget") == null:
		_ok("2-1 盲道常亮（无 RevealTarget）")
	else:
		_fail("2-1 盲道还挂着 RevealTarget，不敲就会是黑的")
	var lines := path.get_node_or_null("PropLines") as MeshInstance3D
	if lines != null:
		var mat := lines.material_override as StandardMaterial3D
		if mat != null and mat.albedo_color.b > 0.3:
			_ok("2-1 盲道线框亮度 %.2f" % mat.albedo_color.b)
		else:
			_fail("2-1 盲道线框太暗，等于看不见")

	# 四处占用必须真的立在盲道上（z 覆盖 0），否则玩家会从旁边溜过去。
	var blockers: Array[String] = ["S21-BIKE-PILE", "S21-PARKED-CAR", "S21-PARCELS", "S21-STALL"]
	for n in blockers:
		var node := level.get_node_or_null(n) as Node3D
		if node == null:
			_fail("2-1 占用物缺失：%s" % n)
			continue
		var shape := _shape_of(node)
		if shape == Vector3.ZERO:
			_fail("2-1 占用物没有碰撞：%s" % n)
			continue
		var lo: float = node.position.z - shape.z * 0.5
		var hi: float = node.position.z + shape.z * 0.5
		if lo < 0.0 and hi > 0.0:
			_ok("2-1 %s 横跨盲道中线（z %.2f..%.2f）" % [n, lo, hi])
		else:
			_fail("2-1 %s 没压住盲道（z %.2f..%.2f）" % [n, lo, hi])

	_flush(level)

# ---------------------------------------------------------------- 2-2

func _test_level22() -> void:
	var level := Level22Builder.new()
	add_child(level)
	level.build()
	await get_tree().process_frame

	var vehicles := get_tree().get_nodes_in_group("silent_vehicles")
	if vehicles.size() == 4:
		_ok("2-2 四条车道上各有一辆车")
	else:
		_fail("2-2 车数不对：%d" % vehicles.size())

	# 回归：车绝不能出生在原点。原点就是玩家出生点，之前因此开局白死一次。
	var too_close := 0
	for v in vehicles:
		var node := v as Node3D
		if node != null and Vector2(node.global_position.x, node.global_position.z).length() < 2.0:
			too_close += 1
	if too_close == 0:
		_ok("2-2 没有车生成在玩家出生点")
	else:
		_fail("2-2 有 %d 辆车生成在出生点附近（开局即死）" % too_close)

	# 车必须真的动，而且是沿 Z 走。
	if not vehicles.is_empty():
		var car := vehicles[0] as Node3D
		var before := car.global_position
		for i in range(10):
			car.call("_physics_process", 0.1)
		var moved: float = absf(car.global_position.z - before.z)
		if moved > 1.0 and absf(car.global_position.x - before.x) < 0.01:
			_ok("2-2 车辆沿 Z 行驶（1s 走了 %.2fm）" % moved)
		else:
			_fail("2-2 车辆没在正确方向上移动（Δz=%.2f）" % moved)

	# 撞到玩家必须触发死亡。
	var player := load("res://scenes/player.tscn").instantiate() as FirstPersonPlayer
	add_child(player)
	var died := [false]
	var handler := func(_reason: String, _kind: String = "") -> void: died[0] = true
	TlaEvents.player_died.connect(handler)
	if not vehicles.is_empty():
		vehicles[0].call("_on_body_entered", player)
	if died[0]:
		_ok("2-2 被静音车撞到会死")
	else:
		_fail("2-2 被车撞到没有触发死亡")
	TlaEvents.player_died.disconnect(handler)
	player.queue_free()

	_flush(level)

# ---------------------------------------------------------------- 2-3

func _test_level23() -> void:
	var level := Level23Builder.new()
	add_child(level)
	level.build()
	await get_tree().process_frame

	var glass := level.get_node_or_null("S23-GLASS-DOOR") as GlassDoor
	if glass == null:
		_fail("2-3 玻璃幕墙缺失")
		_flush(level)
		return
	_ok("2-3 玻璃幕墙存在")

	# 幕墙必须整面封死 15.2m（z -7.6..7.6）。建窄了玩家会从两侧缝里走进去。
	var leaf := glass.get_node_or_null("GlassLeaf") as StaticBody3D
	if leaf != null:
		var shape := _shape_of(leaf)
		if shape.z > 2.3:
			_ok("2-3 门扇宽度 %.2fm" % shape.z)
		else:
			_fail("2-3 门扇宽度异常：%.2f" % shape.z)
	else:
		_fail("2-3 门扇缺失")

	var west := glass.get_node_or_null("GlassSideW") as StaticBody3D
	if west != null:
		var s := _shape_of(west)
		var outer: float = west.position.z - s.z * 0.5
		var inner: float = west.position.z + s.z * 0.5
		if absf(outer + 7.6) < 0.15 and absf(inner + 1.2) < 0.15:
			_ok("2-3 侧玻璃严丝合缝（z %.2f..%.2f）" % [outer, inner])
		else:
			_fail("2-3 侧玻璃有缝（z %.2f..%.2f，应该 -7.6..-1.2）" % [outer, inner])
	else:
		_fail("2-3 侧玻璃缺失")

	# 敲幕墙正面：门必须是"关着的、挡人的"。
	if not glass._opened:
		_ok("2-3 初始状态门是关的")
	else:
		_fail("2-3 初始状态门就开了")

	# 走到门扇正面敲地 → 等于摸到把手 → 开门。
	var knob: Vector3 = leaf.to_global(Vector3(0.0, 1.05 - 3.2 * 0.5, 0.95))
	glass.call("_on_strike_hit", knob + Vector3(-1.2, -1.0, 0.0), Vector3.UP, null, false)
	await get_tree().process_frame
	if glass._opened:
		_ok("2-3 在门扇前敲地可以开门")
	else:
		_fail("2-3 在门扇前敲地打不开门")

	var blocked := false
	if leaf != null:
		for c in leaf.get_children():
			if c is CollisionShape3D and not (c as CollisionShape3D).disabled:
				blocked = true
	if not blocked:
		_ok("2-3 开门后碰撞已撤掉")
	else:
		_fail("2-3 开门后碰撞还在，人会撞在空气上")

	# 隔 3m 远敲不应该开（否则一步到位，找门就失去意义）。
	var far_level := Level23Builder.new()
	add_child(far_level)
	far_level.build()
	await get_tree().process_frame
	var g2 := far_level.get_node_or_null("S23-GLASS-DOOR") as GlassDoor
	var leaf2 := g2.get_node_or_null("GlassLeaf") as StaticBody3D
	var knob2: Vector3 = leaf2.to_global(Vector3(0.0, 1.05 - 3.2 * 0.5, 0.95))
	g2.call("_on_strike_hit", knob2 + Vector3(-4.5, -1.0, 0.0), Vector3.UP, null, false)
	if not g2._opened:
		_ok("2-3 站远了敲门不开（要找把手）")
	else:
		_fail("2-3 隔 4.5m 也能开门，找门这一步没意义")

	_flush(far_level)
	_flush(level)

# ---------------------------------------------------------------- 2-4

func _test_level24() -> void:
	var level := Level24Builder.new()
	add_child(level)
	level.build()
	await get_tree().process_frame

	# 两块牌子，一真一假。文字必须对得上，否则玩家摸到的信息和实际出口不一致。
	var plate_a := level.get_node_or_null("S24-PLATE-A") as TouchPlate
	var plate_b := level.get_node_or_null("S24-PLATE-B") as TouchPlate
	if plate_a != null and plate_b != null:
		_ok("2-4 两块触摸牌都在")
	else:
		_fail("2-4 触摸牌缺失")
		_flush(level)
		return
	if plate_a.read_text.contains("设备间") and plate_b.read_text.contains("出口"):
		_ok("2-4 牌子文字与出口一致（A=设备间 / B=出口）")
	else:
		_fail("2-4 牌子文字不对：A=%s B=%s" % [plate_a.read_text, plate_b.read_text])

	# 摸读要真的把内容说出来。这里直接走读识入口，等价于按 E。
	_lines.clear()
	plate_b.call("_read_plate")
	await get_tree().process_frame
	if not _lines.is_empty() and String(_lines[0]).contains("出口"):
		_ok("2-4 摸读能读出牌子内容")
	else:
		_fail("2-4 摸读没有输出内容")

	# 读过的牌子应该留下痕迹（文字常亮），否则"读过"和"没读过"没区别。
	var label := plate_b.get_node_or_null("PlateText") as Label3D
	if label != null:
		await get_tree().create_timer(0.5).timeout
		if label.modulate.a > 0.3:
			_ok("2-4 摸读后文字留在牌面上")
		else:
			_fail("2-4 摸读后文字仍然不可见")

	# 人流：撞一下要真的把人推开，否则"人挤人"只是摆设。
	var walkers := get_tree().get_nodes_in_group("crowd_walkers")
	if walkers.size() == 4:
		_ok("2-4 站台上四股人流")
	else:
		_fail("2-4 人流数量不对：%d" % walkers.size())

	var player := load("res://scenes/player.tscn").instantiate() as FirstPersonPlayer
	add_child(player)
	player.global_position = Vector3(10.0, 0.1, 0.0)
	player.velocity = Vector3.ZERO
	var pushed_from := player.global_position
	if not walkers.is_empty():
		walkers[0].call("_on_body_entered", player)
	# 推挤走独立通道，要等物理帧走完才看得到位移；
	# 以前这里直接读 velocity，而那条路早被摩擦磨平，断言的其实是"加过速度"不是"推开过人"。
	for i in 45:
		await get_tree().physics_frame
	var pushed := Vector2(player.global_position.x - pushed_from.x, player.global_position.z - pushed_from.z).length()
	if pushed > 0.25:
		_ok("2-4 被行人撞到会被推开（%.2fm）" % pushed)
	else:
		_fail("2-4 被撞了但几乎没有位移（%.2fm），人流是假的" % pushed)

	# 站台边沿必须有判定，否则玩家走到轨道上是无限下坠。
	var fall := level.get_node_or_null("S24-TRACK-FALL") as Hazard
	if fall != null and fall.collision_mask == 1:
		_ok("2-4 站台边沿有坠落判定")
	else:
		_fail("2-4 站台边沿没有坠落判定")

	# 出口必须在 B 门洞后面，不能放在站台正中白给。
	var exit := level.get_node_or_null("S24-EXIT") as LevelExit
	if exit != null and exit.global_position.x > 47.0 and exit.global_position.z > 1.0:
		_ok("2-4 出口藏在正确的门洞里（x=%.1f z=%.1f）" % [exit.global_position.x, exit.global_position.z])
	else:
		_fail("2-4 出口位置不对")

	player.queue_free()
	_flush(level)

# ---------------------------------------------------------------- 断头

func _test_deadend() -> void:
	var level := StoryDeadEnd.new()
	add_child(level)
	level.build()
	await get_tree().process_frame

	var pole := level.get_node_or_null("SDE-POLE") as Node3D
	var path := level.get_node_or_null("SDE-BLIND-PATH") as Node3D
	if pole == null or path == null:
		_fail("断头关 杆或盲道缺失")
		_flush(level)
		return

	var path_end: float = path.position.x + _shape_of(path).x * 0.5
	var gap: float = pole.position.x - path_end
	if gap >= -0.05 and gap < 0.6:
		_ok("盲道尽头正对电线杆（缝 %.2fm）" % gap)
	else:
		_fail("盲道尽头和电线杆之间空档 %.2fm，读不出'被送到杆子上'" % gap)

	# 四句台词一句都不能少。
	var player := load("res://scenes/player.tscn").instantiate() as FirstPersonPlayer
	add_child(player)
	level.call("_on_hit_pole", player)
	await get_tree().create_timer(9.2).timeout

	_expect("它停在一根电线杆上", "撞杆")
	_expect("你怎么不看路啊", "路人的误解")
	_expect("别人听不见", "核心那句")
	_expect("你得自己摸", "断头后的收尾")

	if player.is_physics_processing():
		_ok("断头过场结束后玩家恢复移动")
	else:
		_fail("断头过场结束后玩家卡住（物理没还回来）")

	player.queue_free()
	_flush(level)

# ---------------------------------------------------------------- 围堵

func _test_blockade() -> void:
	var level := StoryBlockade.new()
	add_child(level)
	level.build()
	await get_tree().process_frame

	var blocker := level.get_node_or_null("SBK-BLOCKER") as BlockingScooter
	if blocker == null:
		_fail("围堵关 没有挡路车")
		_flush(level)
		return
	_ok("围堵关 挡路车存在")

	# 敲一下（距离 2m 内）→ 车主出来挪车 → 碰撞撤掉。整个过程约 4.5 秒。
	var before := blocker.global_position
	blocker.call("_on_strike_hit", blocker.global_position + Vector3(1.0, 0.0, 0.0),
		Vector3.UP, null, false)
	await get_tree().create_timer(5.6).timeout

	if blocker.global_position.distance_to(before) > 1.0:
		_ok("围堵关 敲车后车挪开了（%.2fm）" % blocker.global_position.distance_to(before))
	else:
		_fail("围堵关 敲了半天车没动")

	var still_blocks := false
	for c in blocker.get_children():
		if c is CollisionShape3D and not (c as CollisionShape3D).disabled:
			still_blocks = true
	if not still_blocks:
		_ok("围堵关 挪车后碰撞已撤掉")
	else:
		_fail("围堵关 车挪了但碰撞还在，路还是过不去")

	_flush(level)

# ---------------------------------------------------------------- 2-5 门牌

func _test_level25() -> void:
	var seeds: Dictionary = {}
	for trial in range(1, 150):
		var order := Level25Builder.make_layout(trial)
		if order.count(Level25Builder.TARGET) != 1 or order != Level25Builder.make_layout(trial):
			_fail("布局种子无法复现或卫生服务中心不唯一")
			return
		seeds[order.find(Level25Builder.TARGET)] = trial
	if seeds.size() != 5:
		_fail("随机布局没有覆盖五扇门")
		return
	_ok("种子可复现，卫生服务中心会出现在任一门口")

	var original_mode: bool = TlaProgress.realism
	for realism: bool in [false, true]:
		TlaProgress.realism = realism
		for slot in range(5):
			await _test_street_route(int(seeds[slot]), slot, realism)
	await _test_street_listening()
	TlaProgress.realism = original_mode

func _test_street_route(seed_value: int, slot: int, realism: bool) -> void:
	var player := load("res://scenes/player.tscn").instantiate() as FirstPersonPlayer
	add_child(player)
	var level := Level25Builder.new()
	level.layout_seed = seed_value
	add_child(level)
	level.build()
	var finish := [0]
	var on_complete := func(id: int, _style: StringName) -> void:
		if id == 10:
			finish[0] += 1
	TlaEvents.level_completed.connect(on_complete)
	var end := level.get_node_or_null("S25-EXIT") as LevelExit
	var x := Level25Builder.DOOR_X[slot]
	var valid := end != null and end.get_node_or_null("ExitMarker") == null
	valid = valid and level.target_slot == slot and level.direction_hint().contains("第%d个" % (slot + 1))
	var wrong := (slot + 1) % 5
	var wrong_x := Level25Builder.DOOR_X[wrong]
	player.global_position = Vector3(x, 0.04, 6.1)
	await _wait_for_street()
	valid = valid and finish[0] == 0
	await _touch_street_plate(player, level, wrong)
	player.global_position = Vector3(wrong_x, 0.04, 6.1)
	await _wait_for_street()
	valid = valid and not level.confirmed and finish[0] == 0
	await _touch_street_plate(player, level, slot)
	valid = valid and level.confirmed
	player.global_position = Vector3(wrong_x, 0.04, 6.1)
	await _wait_for_street()
	valid = valid and level.confirmed == not realism and finish[0] == 0
	await _touch_street_plate(player, level, slot)
	player.global_position = Vector3(x, 0.04, 6.1)
	await _wait_for_street()
	valid = valid and finish[0] == 1
	if valid:
		_ok("2-5 %s第%d扇门：读牌、错门与到达判定正常" % ["真实模式" if realism else "简单模式", slot + 1])
	else:
		_fail("2-5 %s第%d扇门：摸读或通关流程出错" % ["真实模式" if realism else "简单模式", slot + 1])
	TlaEvents.level_completed.disconnect(on_complete)
	await _flush(level)
	await _flush(player)

func _touch_street_plate(player: FirstPersonPlayer, level: Level25Builder, slot: int) -> void:
	var plate := level.get_node("S25-PLATE-%d" % slot) as TouchPlate
	player.global_position = Vector3(plate.global_position.x, 0.04, 3.48)
	player.rotation.y = PI
	await _wait_for_street()
	var press := InputEventAction.new()
	press.action = "place"
	press.pressed = true
	level._unhandled_input(press)

func _wait_for_street() -> void:
	for i in range(4):
		await get_tree().physics_frame

func _test_street_listening() -> void:
	var player := load("res://scenes/player.tscn").instantiate() as FirstPersonPlayer
	add_child(player)
	var level := Level25Builder.new()
	add_child(level)
	level.build()
	player.global_position = Vector3(6, 0.05, 3.2)
	player.rotation.y = -PI * 0.5
	Input.action_press("listen")
	await _wait_for_street()
	var listening := level.perception.focus and player.listening
	var front := level.perception.step_gain_db(Vector3(9, 0, 3.2))
	var back := level.perception.step_gain_db(Vector3(3, 0, 3.2))
	Input.action_press("trail")
	await _wait_for_street()
	var trail_wins := not player.listening
	Input.action_release("trail")
	player.global_position = Vector3(26, 0.05, 3.2)
	await _wait_for_street()
	var cut := level.perception.interruption > 0.0 and not player.listening
	await get_tree().create_timer(1.3).timeout
	var held_stays_off := not player.listening
	Input.action_release("listen")
	await _wait_for_street()
	Input.action_press("listen")
	await _wait_for_street()
	var restored := player.listening and level.perception.noise > 0.5
	Input.action_release("listen")
	if listening and front > back and trail_wins and cut and held_stays_off and restored:
		_ok("2-5 Q 专注、C 优先、干扰打断和重新专注均正常")
	else:
		_fail("2-5 专注或干扰恢复不正确")
	await _flush(level)
	await _flush(player)

# ---------------------------------------------------------------- ESC 菜单

func _test_pause() -> void:
	var pause := PauseMenu.new()
	add_child(pause)
	await get_tree().process_frame

	if not pause.is_open() and not pause.visible:
		_ok("ESC 菜单 初始是关闭的")
	else:
		_fail("ESC 菜单 一进关就弹出来了")

	# 注意：open() 会把整个 SceneTree 暂停，测试自己也会冻住。
	# 所以这里不能在 open/close 之间 await，必须同一帧里开完就关。
	pause.open()
	var opened: bool = pause.visible and get_tree().paused and pause.is_open()
	pause.close()
	var closed: bool = not pause.visible and not get_tree().paused and not pause.is_open()

	if opened:
		_ok("ESC 菜单 打开时暂停了游戏")
	else:
		_fail("ESC 菜单 打开没有暂停")
	if closed:
		_ok("ESC 菜单 关闭后恢复运行")
	else:
		_fail("ESC 菜单 关闭后没有解暂停，游戏会卡死")

	pause.queue_free()

# ---------------------------------------------------------------- 真实模式

func _test_realism() -> void:
	TlaInjury.set_realism(true)
	TlaInjury.reset()

	if absf(TlaInjury.hearing_scale() - 1.0) < 0.001:
		_ok("真实模式 初始听力满值")
	else:
		_fail("真实模式 初始听力不是满值")

	TlaInjury.apply_impact("wall", 8.0)
	if TlaInjury.head < 100.0:
		_ok("真实模式 撞墙扣头（HEAD %.0f）" % TlaInjury.head)
	else:
		_fail("真实模式 撞墙不扣血")

	# 连续撞头直到听力下降
	for i in range(6):
		TlaInjury.apply_impact("wall", 9.0)
	if TlaInjury.hearing_scale() < 0.95:
		_ok("真实模式 头部重伤后听力下降（×%.2f）" % TlaInjury.hearing_scale())
	else:
		_fail("真实模式 头快撞烂了听力还没掉（%.2f）" % TlaInjury.hearing_scale())

	for i in range(6):
		TlaInjury.apply_impact("trip", 8.0)
	if TlaInjury.limp_scale() < 0.95:
		_ok("真实模式 腿伤后跛行（×%.2f）" % TlaInjury.limp_scale())
	else:
		_fail("真实模式 腿伤不影响速度（%.2f）" % TlaInjury.limp_scale())

	# 普通模式：一行都不该走
	TlaInjury.set_realism(false)
	var before_head: float = TlaInjury.head
	TlaInjury.apply_impact("wall", 20.0)
	if absf(TlaInjury.head - before_head) < 0.001 and absf(TlaInjury.hearing_scale() - 1.0) < 0.001:
		_ok("普通模式 完全不受影响")
	else:
		_fail("普通模式 还在扣血，关不掉")

# ---------------------------------------------------------------- 工具

func _shape_of(node: Node) -> Vector3:
	for c in node.get_children():
		if c is CollisionShape3D:
			var shape := (c as CollisionShape3D).shape
			if shape is BoxShape3D:
				return (shape as BoxShape3D).size
	return Vector3.ZERO

func _expect(fragment: String, label: String) -> void:
	for line in _lines:
		if String(line).contains(fragment):
			_ok("台词：" + label)
			return
	_fail("台词缺失：" + label + "（" + fragment + "）")

func _flush(node: Node) -> void:
	# 必须同步从树上摘掉：queue_free 要等帧末才真正释放，
	# 下一关在同一帧里数 silent_vehicles 会把上一关的车也数进去。
	if is_instance_valid(node) and node.get_parent() == self:
		remove_child(node)
		node.free()

func _ok(msg: String) -> void:
	_passed += 1
	print("  PASS  " + msg)

func _fail(msg: String) -> void:
	_failed += 1
	print("  FAIL  " + msg)

func _finish() -> void:
	print("[CH2 TEST] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
