extends Node

var _passed := 0
var _failed := 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var game := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(game)
	var level := get_tree().get_first_node_in_group("life_levels") as LifeLevel
	if level == null or level.level_id != 12 or DisplayServer.get_name() == "headless":
		_expect(false, "请以实际音频驱动运行，并传入 -- --level=12")
		get_tree().quit(1)
		return
	var perception := level.perception
	var player := perception.player
	var market: AudioStreamPlayer3D
	for child in level.get_children():
		if child is AudioStreamPlayer3D and child.stream != null \
				and child.stream.resource_path.ends_with("market_murmur.wav"):
			market = child
			break
	if market == null:
		_expect(false, "市场的真实底声已挂进关卡")
		get_tree().quit(1)
		return
	_expect(market.playing and market.bus == AudioBus.BUS_WORLD, "实际市场底声正在从原总线播放")
	var original_db := market.volume_db

	# 门面声源在主摊上，另外放一个侧向的既有声音作为竞争声源。
	var peer := AudioStreamPlayer3D.new()
	peer.stream = market.stream
	peer.bus = AudioBus.BUS_WORLD
	peer.unit_size = 3.0
	peer.max_distance = 13.0
	peer.volume_db = -19.0
	level.add_child(peer)
	peer.global_position = Vector3(22.5, 0.9, 2.5)
	peer.play(2.0)
	_place(player, Vector3(25.0, 0.08, 2.5), PI)
	Input.action_press("listen")
	await get_tree().create_timer(0.35).timeout
	_expect(perception.focus and market.bus == StreetPerception.FOCUS_BUS, "对准主摊按住 Q 后选择真实市场声源")
	_expect(peer.playing and peer.bus == AudioBus.BUS_WORLD and is_equal_approx(peer.volume_db, -19.0),
		"侧向竞争声源仍按原音量播放")
	var focus_bus := AudioServer.get_bus_index(StreetPerception.FOCUS_BUS)
	var live_gain := focus_bus >= 0 \
		and AudioServer.get_bus_send(focus_bus) == AudioBus.BUS_WORLD \
		and is_equal_approx(AudioServer.get_bus_volume_db(focus_bus), StreetPerception.FOCUS_BOOST_DB) \
		and AudioServer.get_bus_peak_volume_left_db(focus_bus, 0) > -72.0
	_expect(live_gain, "真实混音有信号，经关注增益送回世界总线")
	market.volume_db = original_db - 2.0
	await get_tree().create_timer(0.15).timeout
	_expect(market.bus == StreetPerception.FOCUS_BUS and is_equal_approx(market.volume_db, original_db - 2.0),
		"锁定期间声源自身的动态音量仍可变化")
	Input.action_release("listen")
	await get_tree().create_timer(0.15).timeout
	_expect(not perception.focus and market.bus == AudioBus.BUS_WORLD \
		and is_equal_approx(market.volume_db, original_db - 2.0), "松开 Q 恢复原总线，保留动态音量")
	market.volume_db = original_db

	_place(player, Vector3(25.0, 0.08, 2.5), 0.0)
	Input.action_press("listen")
	await get_tree().create_timer(0.17).timeout
	_expect(perception.focus and market.bus == AudioBus.BUS_WORLD, "面朝相反方向时无法捕获背后的市场声源")
	Input.action_release("listen")
	await get_tree().create_timer(0.10).timeout
	_place(player, Vector3(25.0, 0.08, -4.5), PI)
	Input.action_press("listen")
	await get_tree().create_timer(0.20).timeout
	_expect(perception.focus and market.bus == AudioBus.BUS_WORLD, "隔着市场原有隔墙无法锁定声源")

	Input.action_release("listen")
	await get_tree().create_timer(0.10).timeout
	_place(player, Vector3(25.0, 0.08, 2.5), PI)
	Input.action_press("listen")
	await get_tree().create_timer(0.20).timeout
	_expect(market.bus == StreetPerception.FOCUS_BUS, "回到摊前可再次关注")
	_place(player, Vector3(3.4, 0.08, 2.5), -PI / 2.0)
	await get_tree().create_timer(0.17).timeout
	_expect(market.bus == AudioBus.BUS_WORLD, "离开市场声源的有效范围后解除关注")
	Input.action_release("listen")
	await get_tree().create_timer(0.10).timeout
	_place(player, Vector3(25.0, 0.08, 2.5), PI)
	Input.action_press("listen")
	await get_tree().create_timer(0.20).timeout
	market.stop()
	await get_tree().create_timer(0.16).timeout
	_expect(market.bus == AudioBus.BUS_WORLD and not is_instance_valid(perception.get("_focused_sound")),
		"停止发声后解除关注，即使还按住 Q")
	market.play(2.0)
	await get_tree().create_timer(0.24).timeout
	_expect(market.bus == StreetPerception.FOCUS_BUS, "新一轮有效发声可再次被选中")
	_expect(perception.interrupt(player.global_position) and market.bus == AudioBus.BUS_WORLD,
		"突发干扰立即清除关注")
	await get_tree().create_timer(StreetPerception.DISTRACTION_TIME + 0.14).timeout
	_expect(not perception.focus and market.bus == AudioBus.BUS_WORLD, "一直按住 Q 不会绕过打断后的松键要求")
	Input.action_release("listen")
	await get_tree().create_timer(0.11).timeout
	Input.action_press("listen")
	await get_tree().create_timer(0.20).timeout
	_expect(market.bus == StreetPerception.FOCUS_BUS, "干扰后松开再按可恢复关注")
	Input.action_press("sweep")
	await get_tree().create_timer(0.16).timeout
	_expect(not perception.focus and market.bus == AudioBus.BUS_WORLD, "同时扫探会暂时解除专注增益")
	Input.action_release("sweep")
	await get_tree().create_timer(0.18).timeout
	_expect(perception.focus and market.bus == StreetPerception.FOCUS_BUS, "扫探结束后按住 Q 可恢复关注")
	get_tree().paused = true
	_expect(market.bus == AudioBus.BUS_WORLD, "暂停立即恢复正常声音路由")
	get_tree().paused = false
	Input.action_release("listen")
	for sound in level.find_children("*", "AudioStreamPlayer3D", true, false):
		sound.stop()
	game.queue_free()
	await get_tree().process_frame
	print("声源关注验证通过 %d 项，失败 %d 项" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _place(player: FirstPersonPlayer, at: Vector3, yaw: float) -> void:
	player.global_position = at
	player.global_rotation.y = yaw
	player.velocity = Vector3.ZERO

func _expect(ok: bool, description: String) -> void:
	if ok:
		_passed += 1
		print("通过：", description)
	else:
		_failed += 1
		push_error("失败：" + description)
