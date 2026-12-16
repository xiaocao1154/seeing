extends Node3D

const PLAYER := preload("res://scenes/player.tscn")
const PROGRESS := preload("res://scripts/autoload/tla_progress.gd")
const MENU := preload("res://scenes/main_menu.tscn")

var _player: FirstPersonPlayer
var _passed := 0
var _failed := 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	_check_legacy_settings()
	TlaProgress.camera_motion = TlaProgress.CameraMotion.LOW
	TlaProgress.camera_fov = 86.0
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(100.0, 1.0, 100.0)
	floor_shape.shape = box
	floor_shape.position.y = -0.5
	floor_body.add_child(floor_shape)
	add_child(floor_body)
	_player = PLAYER.instantiate() as FirstPersonPlayer
	_player.condition = LifeCondition.new()
	add_child(_player)
	await get_tree().create_timer(0.2).timeout
	_expect(get_viewport().get_camera_3d() == _player.visual_camera and _player.ears.is_current(),
		"实际渲染使用视觉相机，空间音频使用独立耳朵")
	_expect(is_equal_approx(_player.visual_camera.fov, 86.0), "进关使用已有视野范围设置")

	Input.action_press("move_up")
	await get_tree().create_timer(0.3).timeout
	var low := await _walk_offset()
	TlaProgress.camera_motion = TlaProgress.CameraMotion.MEDIUM
	var medium := await _walk_offset()
	TlaProgress.camera_motion = TlaProgress.CameraMotion.HIGH
	var high := await _walk_offset()
	Input.action_press("sprint")
	await get_tree().create_timer(0.3).timeout
	var running := await _walk_offset()
	_expect(low > 0.002 and medium > low and high > medium and running > high * 1.3,
		"按住移动和跑步时，镜头起伏按低、中、高递增，跑步有额外重心变化")
	TlaProgress.camera_motion = TlaProgress.CameraMotion.OFF
	await get_tree().process_frame
	await get_tree().process_frame
	var walking_position := _player.global_position
	await get_tree().create_timer(0.13).timeout
	_expect(_player.visual_camera.transform.is_equal_approx(Transform3D.IDENTITY)
		and _player.global_position.distance_to(walking_position) > 0.25,
		"关闭镜头动效立即归零，物理移动照常")
	Input.action_release("move_up")
	Input.action_release("sprint")
	_player.set_physics_process(false)
	TlaProgress.camera_motion = TlaProgress.CameraMotion.HIGH
	await get_tree().create_timer(0.5).timeout

	var look_event := InputEventMouseMotion.new()
	look_event.relative = Vector2(21.0, -12.0)
	var old_forward := _player.head_camera.global_basis.z
	_player._input(look_event)
	await get_tree().process_frame
	await get_tree().process_frame
	var head_before := _player.head_camera.global_transform
	var ray_before := _player.strike_ray.global_transform
	var probe_before := _player.probe.global_transform
	var body_before := _player.global_transform
	_expect(not head_before.basis.z.is_equal_approx(old_forward)
		and not _player.visual_camera.global_basis.z.is_equal_approx(head_before.basis.z),
		"转头立刻改变实际方向，画面仅有很小的视觉滞后")
	TlaEvents.impact_hit.emit("bump", 0.80)
	await get_tree().process_frame
	await get_tree().process_frame
	_expect(absf(_player.visual_camera.rotation.z) > 0.02 and absf(_player.visual_camera.rotation.z) < 0.057,
		"推挤触发短促、有限的侧倾")
	_expect(_player.head_camera.global_transform.is_equal_approx(head_before)
		and _player.ears.global_transform.is_equal_approx(head_before)
		and _player.strike_ray.global_transform.is_equal_approx(ray_before)
		and _player.probe.global_transform.is_equal_approx(probe_before)
		and _player.global_transform.is_equal_approx(body_before),
		"转头惯性、推挤镜头不改变碰撞、盲杖、射线及听声方向")
	await get_tree().create_timer(0.7).timeout
	_expect(_player.visual_camera.rotation.length() < 0.001, "推挤和转头后的镜头迅速回正")
	TlaProgress.camera_motion = TlaProgress.CameraMotion.OFF
	_player.story_camera_offset = Vector3(0.0, -0.2, 0.0)
	_player.story_camera_angles = Vector3(-0.06, 0.0, 0.10)
	await get_tree().process_frame
	await get_tree().process_frame
	_expect(_player.visual_camera.transform.is_equal_approx(Transform3D.IDENTITY), "关闭档同样关闭剧情镜头晃动")
	if OS.get_cmdline_user_args().has("--write-test-config"):
		await _check_settings_buttons()
	print("[CAMERA TEST] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _walk_offset() -> float:
	var end := Time.get_ticks_msec() + 900
	var peak := 0.0
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame
		peak = maxf(peak, absf(_player.visual_camera.position.y))
	return peak

func _check_legacy_settings() -> void:
	var progress := PROGRESS.new()
	var config := ConfigFile.new()
	progress._load_camera_settings(config)
	_expect(progress.camera_motion == TlaProgress.CameraMotion.LOW, "新用户和未配置档位的存档默认低档")
	config.set_value("settings", "stable_camera", true)
	progress._load_camera_settings(config)
	_expect(progress.camera_motion == TlaProgress.CameraMotion.OFF, "老存档稳定镜头开启时迁移到关闭档")
	config.set_value("settings", "camera_motion", TlaProgress.CameraMotion.HIGH)
	progress._load_camera_settings(config)
	_expect(progress.camera_motion == TlaProgress.CameraMotion.HIGH and not progress.stable_camera,
		"已有四档设置优先于旧的稳定镜头开关")
	progress.free()

func _check_settings_buttons() -> void:
	if not OS.get_user_data_dir().contains("seeing-v41-camera-agent"):
		_expect(false, "写入设置测试必须在隔离的 Windows 用户数据路径运行")
		return
	var pause_menu := PauseMenu.new()
	add_child(pause_menu)
	pause_menu.open()
	pause_menu._show_settings()
	pause_menu._camera_motion_button.pressed.emit()
	_expect(pause_menu._camera_motion_button.text.ends_with("低"), "关内暂停设置能切换并显示新档位")
	pause_menu.close()
	pause_menu.queue_free()
	var menu := MENU.instantiate()
	add_child(menu)
	await get_tree().process_frame
	menu._open_settings()
	var camera: Button
	for node in menu.find_children("*", "Button", true, false):
		if node.text.begins_with("镜头动效"):
			camera = node
			break
	if camera != null:
		camera.pressed.emit()
	var progress := PROGRESS.new()
	progress._load()
	_expect(camera != null and camera.text.ends_with("中") and progress.camera_motion == TlaProgress.CameraMotion.MEDIUM,
		"主菜单保留暂停设置的同一个档位，修改后重新读盘一致")
	progress.free()

func _expect(ok: bool, description: String) -> void:
	if ok:
		_passed += 1
		print("  PASS  " + description)
	else:
		_failed += 1
		print("  FAIL  " + description)
