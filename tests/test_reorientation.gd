extends Node3D

const Recovery := preload("res://scripts/player/reorientation.gd")
const PLAYER := preload("res://scenes/player.tscn")
const MARKET_SOUND := preload("res://assets/audio/ambience.wav")

var _player: FirstPersonPlayer
var _street: StreetPerception
var _recovery: Recovery
var _walker: CrowdWalker
var _rail: StaticBody3D
var _market: AudioStreamPlayer3D
var _known_landmark := ""
var _realism_before := false
var _special_count := 0
var _passed := 0
var _failed := 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	_realism_before = TlaProgress.realism
	TlaProgress.realism = false
	var pavement := _body(Vector3(0, -0.13, 0), Vector3(36, 0.26, 36))
	pavement.set_meta("material_id", &"metal")
	_rail = _body(Vector3(0, 0.50, -0.84), Vector3(4, 1.15, 0.16))
	_player = PLAYER.instantiate() as FirstPersonPlayer
	add_child(_player)
	_player.global_position = Vector3(0, 0.04, 0)
	_player.condition = LifeCondition.new()
	_street = StreetPerception.new()
	_street.player = _player
	add_child(_street)
	_recovery = Recovery.new()
	add_child(_recovery)
	_recovery.setup(_street, func() -> String: return _known_landmark)
	_walker = CrowdWalker.new()
	_walker.position = Vector3(9, 0, 0.4)
	_walker.setup(_walker.position, _walker.position, 0.0)
	_walker.push_strength = 1.2
	_walker.street = _street
	add_child(_walker)
	_walker.body_entered.connect(func(body: Node3D) -> void:
		if body == _player and _street.interrupt(_walker.global_position) and _recovery.disorient():
			_special_count += 1)
	await _ticks(8)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_key_v()
	_expect(not _recovery.is_disoriented() and _recovery.guidance().is_empty(),
		"平时按 V 不会给额外提示")
	_expect(not _recovery.disorient(), "普通状态无法启动重新定位")
	_street.set_thought("原来的任务。")
	await _ticks(1)
	_expect(String(_street.get("_thought_text")) == "原来的任务。", "平时原任务心声保留")
	_expect(_street.interrupt(_player.global_position), "普通打断仍正常生效")
	_key_v()
	_expect(not _recovery.is_disoriented(), "普通打断不会开放 V")
	await get_tree().create_timer(StreetPerception.DISTRACTION_COOLDOWN + 0.1).timeout

	_player.rotation.y = PI
	Input.action_press("sweep")
	await _ticks(12)
	Input.action_release("sweep")
	var sweep_memory: Dictionary = _recovery.get("_touch")
	_expect(sweep_memory.get("label") == TlaConfig.get_material(&"metal").display_name,
		"一次短暂 X 扫探也会留下真实地面线索")
	_player.rotation.y = 0.0
	Input.action_press("trail")
	await _ticks(13)
	var tested_contact := _player.active_touch.contact_body == _rail
	_expect(tested_contact, "先实际摸到近处扶栏")
	if tested_contact:
		_known_landmark = "小区入口的铁扶栏"
	Input.action_release("trail")
	var has_audio := DisplayServer.get_name() != "headless"
	if has_audio:
		await _hear_market()
	await _push_from_walker()
	_expect(_special_count == 1 and _recovery.is_disoriented(), "真实 NPC 触碰才开启这一次重新定位")
	_key_v()
	_expect(_recovery.guidance().contains("刚才被带偏了"), "打断尚未恢复时不能跳过等待")
	await get_tree().create_timer(StreetPerception.DISTRACTION_TIME + 0.08).timeout

	_key_v()
	var words := _recovery.guidance()
	_expect(words.contains("铁扶栏") and words.contains("刚触到手边的边缘"), "普通模式整理实际触觉和先前记录")
	if has_audio:
		_expect(words.contains("刚听到市场底声"), "真实 Q 声源也被加入历史线索")
	else:
		_expect(not words.contains("市场底声"), "虚拟音频模式不会虚构听到的线索")
	_expect(words.contains("自己转向确认") and not words.contains("坐标"), "提示请玩家自己确认，不显示坐标")
	var from := _player.global_position
	var original_yaw := _player.rotation.y
	_player.rotation.y += 0.53
	Input.action_press("move_down")
	await _ticks(12)
	Input.action_release("move_down")
	_expect(_player.global_position.distance_to(from) > 0.03, "整理线索时仍可以移动")
	var turned := _player.rotation.y
	_key_v()
	_expect((not _recovery.is_disoriented() and is_equal_approx(_player.rotation.y, turned)
		and not is_equal_approx(turned, original_yaw)), "第二次 V 保留玩家自行选定的朝向并回到探索")
	await get_tree().create_timer(StreetPerception.DISTRACTION_COOLDOWN).timeout
	TlaProgress.realism = true
	await _push_from_walker()
	await get_tree().create_timer(StreetPerception.DISTRACTION_TIME + 0.08).timeout
	_key_v()
	var concise := _recovery.guidance()
	_expect(_special_count == 2 and _recovery.is_disoriented() and concise.contains("铁扶栏")
		and concise.length() < words.length() and not concise.contains("刚触到"), "真实模式只留一条简短已知线索")
	_player.global_position = Vector3(0, 0.04, 14.0)
	await _ticks(5)
	_expect(not _recovery.is_disoriented(), "自行走远后不再保留事件模式")
	await _verify_detour()
	TlaProgress.realism = _realism_before
	if is_instance_valid(_market):
		_market.stop()
	for child: Node in get_children():
		child.queue_free()
	await get_tree().process_frame
	print("重新定位检查通过 %d 项，失败 %d 项" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _verify_detour() -> void:
	TlaProgress.realism = false
	_known_landmark = ""
	_player.global_position = Vector3(0, 0.04, 0)
	_player.rotation.y = 0.0
	_walker.global_position = Vector3(9, 0, 0.4)
	_rail.set_meta("orientation_subject", &"roadworks")
	_rail.set_meta("orientation_fact", &"blocked")
	_rail.set_meta("orientation_hint", "施工护栏")
	await _ticks(4)
	_expect(_street.interruption <= 0.0 and _recovery.begin_detour()
		and _recovery.guidance().contains("临时走不通"), "施工可独立触发重新定位，无须先被推搡")
	_expect(not _recovery.begin_detour(), "反复碰到同一事件不会刷新计时")
	_key_v()
	_key_v(true)
	_expect(_recovery.guidance().contains("临时走不通"), "Shift+V 暂放整理，保留本轮重新尝试机会")
	_key_v()
	_expect(_recovery.guidance().contains("再按 V"), "暂放后 V 可重新开始")

	Input.action_press("trail")
	await _ticks(12)
	Input.action_release("trail")
	_recovery.record_interaction("施工告示写着小路封闭", &"roadworks", 0.94, &"blocked")
	_expect(_recovery.guidance().contains("刚触到施工护栏")
		and _recovery.guidance().contains("刚确认施工告示写着小路封闭")
		and _recovery.guidance().contains("线索能对上"), "实摸护栏和施工告示作为不同方式的信息互证")
	_recovery.record_recall({"feature": "以前记得小路开着", "id": &"roadworks", "fact": &"open",
		"reliability": 0.85, "confirmed_msec": Time.get_ticks_msec()})
	_expect(_recovery.guidance().contains("线索有出入"), "同一地点的旧记忆和现场线索矛盾时给出提醒")
	TlaProgress.realism = true
	await _ticks(8)
	_expect(_recovery.guidance().contains("线索对不上") and not _recovery.guidance().contains("小路开着"),
		"真实模式碰到矛盾只提示再次确认")
	_recovery.record_recall({"feature": "以前记得小路开着", "id": &"roadworks", "fact": &"open",
		"reliability": 0.85, "confirmed_msec": Time.get_ticks_msec() - 46000})
	_expect(not _recovery.guidance().contains("对不上") and _recovery.guidance().contains("刚确认施工告示"),
		"按 F 回想过期记忆也不会把它算作新线索")
	_recovery.record_interaction("现场传来不确定的说法", &"roadworks", 0.15, &"open")
	_expect(not _recovery.guidance().contains("不确定的说法") and not _recovery.guidance().contains("对不上"),
		"可靠性太低的信息不参与确认或矛盾判断")
	_player.global_position.x += 8.0
	await _ticks(8)
	_expect(_recovery.is_disoriented() and not _recovery.guidance().contains("施工护栏")
		and _recovery.guidance().contains("摸摸手边"), "走远后当前事件仍可整理，原处的短时线索不跟随玩家")
	_key_v(true)
	_key_v(true)
	_expect(not _recovery.is_disoriented(), "暂放后再次按 Shift+V 可离开整个事件")

func _hear_market() -> void:
	AudioBus.build()
	_market = AudioStreamPlayer3D.new()
	_market.stream = MARKET_SOUND
	_market.bus = AudioBus.BUS_WORLD
	_market.max_distance = 10.0
	_market.volume_db = -18.0
	_market.position = Vector3(0, 1.0, -0.52)
	_market.set_meta("orientation_hint", "市场底声")
	add_child(_market)
	_market.play(3.0)
	Input.action_press("listen")
	await _ticks(16)
	_expect(_market.playing and _street.focused_sound_evidence() == "市场底声", "实际音频中先用 Q 听清市场底声")
	Input.action_release("listen")
	await _ticks(2)
	_market.stop()

func _push_from_walker() -> void:
	_walker.global_position = Vector3(9, 0, 0.4)
	await _ticks(5)
	_walker.global_position = _player.global_position + Vector3(0, 0, 0.42)
	_walker.position.y = 0.0
	await _ticks(6)

func _body(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	return body

func _key_v(shift_pressed: bool = false) -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_V
	key.physical_keycode = KEY_V
	key.pressed = true
	key.shift_pressed = shift_pressed
	get_window().push_input(key)
	var release := key.duplicate() as InputEventKey
	release.pressed = false
	get_window().push_input(release)

func _ticks(count: int) -> void:
	for i in range(count):
		await get_tree().physics_frame

func _expect(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
		print("通过：", message)
	else:
		_failed += 1
		push_error("失败：" + message)
