extends "res://tests/test_market_lane.gd"

# 需要有声窗口。只在内存里比较左右声道，结束时不保留录音。
var _notes: Array[String] = []
var _voices: Array[Node]
var _last_voice := {}
var _gains: Array[float] = []

func _run() -> void:
	if DisplayServer.get_name() == "headless" or not OS.get_user_data_dir().replace("\\","/").contains("/.godot/seeing-v5-save-"):
		push_error("请使用窗口和隔离存档运行市场听觉测试")
		get_tree().quit(2)
		return
	TlaProgress.select(17)
	TlaProgress.enter_level(17, true, true)
	TlaProgress.stable_camera = true
	TlaEvents.impact_hit.connect(func(kind: String, _severity: float) -> void: _kinds.append(kind))
	var main := MAIN.instantiate()
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	var day := get_tree().get_first_node_in_group("life_levels") as NeighborhoodLevel
	_player = day.perception.player
	# 窗口测试时隔离桌面上的实际键鼠，保留脚本发出的动作和真实混音。
	for action in InputMap.get_actions():
		InputMap.action_erase_events(action)
		Input.action_release(action)
	_player.set_process_input(false)
	main.set_process_input(false)
	await _frames(35)
	_voices = get_tree().root.find_children("SfxVoice*", "AudioStreamPlayer", true, false)
	_expect(not _voices.is_empty(), "找到实际效果声播放器")
	var stall := day.find_child("ProduceCrates", true, false) as AudioStreamPlayer3D
	_expect(stall != null, "菜摊有独立空间声源")
	if stall:
		await _stereo(stall)
	var clips := ["impact_heavy.wav", "impact_light.wav", "trip.wav"]
	var starts := [74.65,77.43,79.02]
	for i in 3:
		await _position(29.44, starts[i])
		_notes.clear()
		_gains.clear()
		Input.action_press("move_up")
		for tick in 74:
			await _frames(1)
			_sample()
		Input.action_release("move_up")
		print("慢走接触 ", i, " ", _notes, " ", _gains, " ", _player.global_position)
		_expect(_notes == [clips[i]] and _gains[0] <= -9.0, "持续顶住障碍只响一次轻声 %s" % clips[i])
		_expect(_kinds.is_empty() and _player._market_head_hits == 0 and _player._market_fall_left <= 0.0 and _player._impact_lock <= 0.0, "慢走不受伤、不停步")
		await _frames(25)
	for i in 3:
		_notes.clear()
		_gains.clear()
		_expect(_player.condition.can_sprint() and not get_tree().paused, "跑前已恢复体力且窗口未暂停")
		await _run_into(29.44, starts[i], ["market_head","market_chest","trip"][i])
		_sample()
		print("跑步接触 ", i, " ", _notes, " ", _gains)
		_expect(_notes == [clips[i]] and _gains[0] > -9.0 and _player.visual_camera.transform == Transform3D.IDENTITY, "冲撞有对应的强音，稳镜不晃")
		await _frames(155)
	# 先卸载场景，等混音线程处理完最后一组播放请求。
	_voices.clear()
	_last_voice.clear()
	main.queue_free()
	await get_tree().create_timer(0.4).timeout
	print("市场听觉通过 %d 项，失败 %d 项" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _sample() -> void:
	for node in _voices:
		var p := node as AudioStreamPlayer
		if p.playing and p.stream != null:
			var clip := p.stream.resource_path.get_file()
			if clip in ["impact_heavy.wav","impact_light.wav","trip.wav"] and _last_voice.get(p) != clip:
				_notes.append(clip)
				_gains.append(p.volume_db)
			_last_voice[p] = clip
		else:
			_last_voice.erase(p)

func _stereo(stall: AudioStreamPlayer3D) -> void:
	_expect(stall.bus == AudioBus.BUS_WORLD and not stall.playing, "家门口没有菜摊提示音")
	var bus := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(bus, "CrateCheck")
	AudioServer.set_bus_send(bus, stall.bus)
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 2.0
	AudioServer.add_bus_effect(bus, capture)
	var previous := stall.bus
	stall.bus = &"CrateCheck"
	await _position(26, 77)
	for forward in [true, false]:
		if not forward:
			_player.rotation.y = 0.0
			await _frames(12)
		capture.clear_buffer()
		var energy := Vector2.ZERO
		var started := 0
		var pitch := 0.0
		for i in 360:
			await _frames(1)
			if stall.playing and stall.pitch_scale != pitch:
				started += 1
			pitch = stall.pitch_scale if stall.playing else 0.0
			var n := capture.get_frames_available()
			if n > 0:
				for frame in capture.get_buffer(n):
					energy += frame * frame
			if started >= 2 and not stall.playing:
				break
		print("木筐声道能量 左/右 ", energy, " 敲击次数 ", started)
		_expect(started >= 2 and energy.length() > 0.0001, "收到了实际音频信号")
		_expect(energy.y > energy.x * 1.1 if forward else energy.x > energy.y * 1.1, "同一位置转身后木筐声换侧")
	stall.bus = previous
	AudioServer.remove_bus(bus)
	await _position(26, 72)
	await _frames(65)
	print("离场采样 ", _player.global_position, " ", (get_tree().get_first_node_in_group("life_levels") as NeighborhoodLevel).active_region().id)
	_expect(not stall.playing, "离开摊区停声")
	await _position(26, 82.2)
	_player.rotation.y = atan2(4.0, -2.8)
	var day := get_tree().get_first_node_in_group("life_levels") as NeighborhoodLevel
	var heard := false
	for i in 115:
		Input.action_press("listen")
		await _frames(1)
		if day.perception.focused_sound_evidence().contains("木筐"):
			heard = true
			break
	Input.action_release("listen")
	_expect(heard, "站在宽道上对准摊位，专注聆听能选到木筐")
	await _frames(16)
	_expect(stall.bus == previous and day.perception.focused_sound_evidence().is_empty(), "松手恢复环境混音")
