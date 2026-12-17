extends Node

# 运行真实主场景，检查听觉线索能不能在过街前、买菜后继续工作。
var _level: NeighborhoodLevel
var _player: FirstPersonPlayer
var _passed := 0
var _failed := 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var game := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(game)
	_level = get_tree().get_first_node_in_group("life_levels") as NeighborhoodLevel
	if _level == null or _level.level_id != 17:
		push_error("请在命令末尾传入 -- --level=17")
		get_tree().quit(1)
		return
	_player = _level.perception.player
	var bed := _level.perception.audio.get_node("AmbientBed") as AudioStreamPlayer
	_expect(_loops(bed.stream), "本人周围的底声用原素材持续循环")
	if DisplayServer.get_name() != "headless":
		await _test_vehicle(bed)
	var released: WeakRef = weakref(_level._sound)
	game.queue_free()
	await get_tree().process_frame
	await get_tree().create_timer(0.25).timeout
	_expect(released.get_ref() == null, "退出关卡释放区域声音节点")
	print("周六实景声学验证通过 %d 项，失败 %d 项" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _test_vehicle(bed: AudioStreamPlayer) -> void:
	_place(Vector3(54, 0.08, 24), -PI / 2.0)
	var vehicle := _level._vehicles.front() as SilentVehicle
	var engine := vehicle.get_node("EngineLoop") as AudioStreamPlayer3D
	_expect(_loops(engine.stream), "有声车以原有素材循环播放")
	await get_tree().create_timer(2.65).timeout
	_expect(engine.playing and engine.get_playback_position() > 0.0, "走到路口时，两秒的发动机素材仍有声")
	vehicle.set_crossing_hold(true)
	await get_tree().create_timer(0.23).timeout
	_expect(engine.playing and is_equal_approx(engine.pitch_scale, SilentVehicle.HOLD_PITCH_SCALE)
		and is_equal_approx(engine.volume_db, SilentVehicle.HOLD_VOLUME_DB), "停车等候时仍保留怠速声")
	vehicle.set_crossing_hold(false)
	await get_tree().create_timer(4.0).timeout
	_expect(bed.playing and bed.get_playback_position() > 0.0, "七秒后底声仍在播放")

func _loops(stream: AudioStream) -> bool:
	var wave := stream as AudioStreamWAV
	if wave == null:
		return false
	print("播放配置 ", wave.resource_path, " ", wave.loop_mode, " ", wave.loop_begin, "..", wave.loop_end)
	return wave.loop_mode == AudioStreamWAV.LOOP_FORWARD and wave.loop_end > wave.loop_begin

func _place(at: Vector3, yaw: float) -> void:
	_player.global_position = at
	_player.rotation.y = yaw
	_player.velocity = Vector3.ZERO

func _expect(ok: bool, text: String) -> void:
	if ok:
		_passed += 1
		print("通过 ", text)
	else:
		_failed += 1
		push_error("失败 " + text)
