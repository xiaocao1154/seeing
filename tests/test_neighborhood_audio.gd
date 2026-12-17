extends Node3D

const Sound := preload("res://scripts/audio/neighborhood_audio.gd")

var _player: FirstPersonPlayer
var _street: StreetPerception
var _sound: Sound
var _region := {"id": "street", "space": "street", "noise": 0.24, "familiarity": 0.70}
var _passed := 0
var _failed := 0

func _ready() -> void:
	call_deferred("_run")

func _physics_process(delta: float) -> void:
	if _sound != null:
		_sound.update_listener(_region, delta)

func _run() -> void:
	_add_box(Vector3(0.0, -0.5, 0.0), Vector3(100.0, 1.0, 100.0))
	_player = (load("res://scenes/player.tscn") as PackedScene).instantiate() as FirstPersonPlayer
	add_child(_player)
	_place(Vector3(0.0, 0.06, 2.0))
	_street = StreetPerception.new()
	_street.player = _player
	_street.environment_at = func(_at: Vector3) -> Vector2:
		return Vector2(_region["noise"], _region["familiarity"])
	add_child(_street)
	_sound = Sound.new()
	add_child(_sound)
	# 公开源码没有发行包内的市场录音。只在测试场景中用现有的可定位循环音检查混音。
	var sample := "life/market_murmur.wav"
	if not ResourceLoader.exists("res://assets/audio/" + sample):
		sample = "vehicle_car.wav"
		print("公开源码使用车辆循环音测试总线和遮挡，未测试发行包市场录音。")
	_sound.setup(_street, [
		{"id": "market", "position": [0.0, 6.0], "stream": sample,
			"db": -24.0, "range": 17.0, "height": 1.3},
		{"id": "park", "position": [0.0, 30.0], "stream": "res://assets/audio/ambience.wav",
			"db": -36.0, "range": 13.0},
	])
	var market := _sound.get_source(&"market")
	var park := _sound.get_source(&"park")
	if market == null or park == null:
		_expect(false, "两处均加载了现有音源")
		get_tree().quit(1)
		return
	_expect(market.global_position.is_equal_approx(Vector3(0.0, 1.3, 6.0)),
		"市场区域按真实配置位置放置空间声源")
	_expect(is_equal_approx(park.max_distance, 13.0) and park.bus == AudioBus.BUS_ZONES,
		"公园采用独立距离与空间环境总线")
	for source in [market, park]:
		var wave := source.stream as AudioStreamWAV
		_expect(wave != null and wave.loop_mode == AudioStreamWAV.LOOP_FORWARD
			and wave.loop_end > wave.loop_begin, "WAV 配置了真实正向循环")
	await get_tree().create_timer(0.75).timeout
	var reverb_bus := AudioServer.get_bus_index(AudioBus.BUS_VERB)
	var reverb := AudioServer.get_bus_effect(reverb_bus, 0) as AudioEffectReverb
	var outside_wet := reverb.wet
	_expect(AudioBus.current_space() == &"street" and is_equal_approx(outside_wet, 0.05),
		"室外使用街道混响")
	_region = {"id": "indoor", "space": "corridor", "noise": 0.70, "familiarity": 0.55}
	await get_tree().create_timer(0.18).timeout
	_expect(AudioBus.current_space() == &"corridor" and reverb.wet > outside_wet and reverb.wet < 0.235,
		"进入楼道后平滑过渡，不在点位上突变")
	await get_tree().create_timer(0.74).timeout
	_expect(is_equal_approx(reverb.wet, 0.24) and is_equal_approx(reverb.room_size, 0.34),
		"过渡完成后应用完整楼道混响")
	_expect(_street.noise > 0.39 and _street.step_gain_db(market.global_position) < -3.8,
		"共享感知实际提高环境噪声并掩蔽脚步")
	if DisplayServer.get_name() != "headless":
		await _run_live_audio(market, park)
	else:
		_expect(not market.playing and not park.playing, "无窗口测试跳过实时音频，数据和混响仍可验证")
	market.stop()
	park.stop()
	_sound.queue_free()
	_sound = null
	await get_tree().process_frame
	print("社区区域声学验证通过 %d 项，失败 %d 项" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _run_live_audio(market: AudioStreamPlayer3D, park: AudioStreamPlayer3D) -> void:
	var world := AudioServer.get_bus_index(AudioBus.BUS_ZONES)
	_expect(market.playing and AudioServer.get_bus_peak_volume_left_db(world, 0) > -65.0,
		"实际混音有近处测试声源")
	var reverb_bus := AudioServer.get_bus_index(AudioBus.BUS_VERB)
	_expect(AudioServer.get_bus_peak_volume_left_db(reverb_bus, 0) > -68.0,
		"实际世界声音经过空间混响总线")
	_expect(not park.playing, "远处公园声源未开始解码")
	var near_gain := market.volume_db
	var wall := _add_box(Vector3(0.0, 1.0, 4.0), Vector3(3.0, 2.0, 0.2))
	await get_tree().create_timer(0.34).timeout
	_expect(market.playing and market.volume_db < near_gain - 7.0, "真实墙体适度降低声源强度")
	wall.queue_free()
	await get_tree().create_timer(0.35).timeout
	_expect(is_equal_approx(market.volume_db, near_gain), "移除遮挡后恢复正常音量")
	Input.action_press("listen")
	await get_tree().create_timer(0.27).timeout
	_expect(_street.focus and market.bus == StreetPerception.FOCUS_BUS,
		"同一空间音源可被原有 Q 键选中")
	Input.action_release("listen")
	await get_tree().create_timer(0.14).timeout
	_expect(market.bus == AudioBus.BUS_ZONES, "退出 Q 后正常回到原环境总线")
	market.play(market.stream.get_length() - 0.12)
	await get_tree().create_timer(0.42).timeout
	_expect(market.playing and market.get_playback_position() < 1.0, "混音真实播放回到循环起点")
	_place(Vector3(0.0, 0.05, 20.5))
	await get_tree().create_timer(0.35).timeout
	_expect(market.playing and market.volume_db < near_gain - 12.0, "仍在范围内但已随距离减弱")
	_place(Vector3(0.0, 0.05, 27.0))
	await get_tree().create_timer(0.75).timeout
	_expect(not market.playing and park.playing and park.volume_db <= -35.0,
		"离开市场后退出其循环，公园从独立声源安静淡入")

func _add_box(at: Vector3, size: Vector3) -> StaticBody3D:
	var solid := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	solid.add_child(shape)
	add_child(solid)
	solid.global_position = at
	return solid

func _place(at: Vector3) -> void:
	_player.global_position = at
	_player.global_rotation.y = PI
	_player.velocity = Vector3.ZERO

func _expect(ok: bool, description: String) -> void:
	if ok:
		_passed += 1
		print("通过：", description)
	else:
		_failed += 1
		push_error("失败：" + description)
