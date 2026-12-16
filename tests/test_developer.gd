extends Node

var _passed := 0
var _failed := 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var tree := get_tree()
	var menu := (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
	add_child(menu)
	await tree.process_frame
	var version := menu.find_child("VersionLabel", true, false) as Label
	var track := menu.find_child("MenuAmb", true, false) as AudioStreamPlayer
	var stream := track.stream as AudioStreamMP3
	_expect(stream != null and stream.loop and stream.get_length() > 10.0, "菜单载入用户提供的循环 MP3")
	_expect(not TlaDeveloper.unlocked, "新进程默认锁定")
	for i in range(4):
		TlaDeveloper.click_version(i * 99)
	_expect(not TlaDeveloper.click_version(1500), "间隔超过一秒重新计数")
	# 让实际点击接管新一轮，避免测试时钟影响菜单信号。
	TlaDeveloper.set("_clicks", 0)
	TlaDeveloper.set("_last_click", -1)
	for i in range(4):
		_click(version.get_global_rect().get_center())
	_expect(not TlaDeveloper.unlocked, "点击四次依然锁定")
	_click(version.get_global_rect().get_center())
	_expect(TlaDeveloper.unlocked, "真实菜单点击第五次解锁")
	if DisplayServer.get_name() != "headless":
		await tree.create_timer(0.52).timeout
		_expect(track.playing and track.get_playback_position() > 0.02, "Windows 音频驱动下实际开始播放菜单音乐")
		var menu_audio := track.get_parent() as MenuAudio
		menu_audio.fade_out(0.06)
		await tree.create_timer(0.12).timeout
		_expect(not track.playing, "入关淡出结束时音乐停止")
	menu.queue_free()
	await menu.tree_exited
	await tree.process_frame
	_expect(not is_instance_valid(track), "菜单销毁时音乐节点一同移除")

	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	var developer := main.get_node("DeveloperView") as DeveloperView
	var level := developer.get("_level") as StructureBuilder
	var level_id := int(main.get("_level_id"))
	var goal := String(developer.get("_goal"))
	var player := main.get("_player") as FirstPersonPlayer
	var filter := developer.get("_vision") as VisionFilter
	var readout := developer.get("_readout") as Label
	var camera_environment := player.head_camera.environment
	_expect(main.find_child("MenuAmb", true, false) == null, "进关后没有菜单音乐节点")
	_expect(filter.visible and not developer.is_processing(), "解锁后进关默认有限视野且不刷新")
	TlaDeveloper.unlocked = false
	_key(KEY_F1)
	_expect(filter.visible, "未解锁的 F1 无权切换")
	TlaDeveloper.unlocked = true
	await tree.create_timer(1.05).timeout
	var target := tree.get_first_node_in_group("reveal_targets") as RevealTarget
	var original_material := target.solid_mesh.material_override
	var original_layers := target.solid_mesh.layers
	var before_position := player.global_position
	var before_time := (level as Level31Builder).remaining if level is Level31Builder else 0.0
	var dark := await _capture("%d_dark" % level_id)
	_key(KEY_F1)
	_expect(not filter.visible and player.head_camera.environment != camera_environment, "F1 关闭原滤镜并切入中性照明")
	_expect(player.global_position == before_position and target.solid_mesh.material_override == original_material,
		"切换保留位置和原版材质对象")
	_expect(developer.get("_copies").size() > 0 and target.solid_mesh.layers == 0,
		"关卡实际几何使用独立调试副本")
	_expect(readout.text.contains(TlaProgress.level_title(level_id)) and readout.text.contains(goal),
		"数据面板显示实际关卡与任务")
	var has_routes := not (tree.get_nodes_in_group("crowd_walkers").is_empty()
		and tree.get_nodes_in_group("silent_vehicles").is_empty())
	var routes := developer.get("_routes") as ImmediateMesh
	_expect(routes.get_surface_count() == int(has_routes), "按本关真实行人和车辆绘制路线")
	_key(KEY_F3)
	_expect(routes.get_surface_count() == 0, "F3 隐藏路线")
	_key(KEY_F3)
	_key(KEY_F2)
	_expect(developer.get("_collision_copies").size() > 0, "F2 显示实际碰撞形状")
	_key(KEY_F2)
	_key(KEY_F4)
	_expect(developer.get("_sound_enabled"), "F4 开关空间声源标记")
	_key(KEY_F5)
	_expect(not readout.is_visible_in_tree(), "F5 隐藏面板")
	_key(KEY_F5)
	target.trigger()
	_expect(target.is_revealing(), "通透视图里原有显形状态仍会更新")
	var light := await _capture("%d_light" % level_id)
	if not is_nan(dark) and not is_nan(light):
		_expect(light > dark + 0.08, "实际画面中通透视图显著提亮")
	if level is Level31Builder:
		await tree.create_timer(0.15).timeout
		_expect((level as Level31Builder).remaining < before_time, "通透视图中预约继续计时")
	_key(KEY_F1)
	_expect(filter.visible and target.solid_mesh.layers == original_layers
		and player.head_camera.environment == camera_environment and not developer.is_processing(),
		"F1 恢复滤镜、可见层和原环境并停止刷新")
	var restored := await _capture("%d_restored" % level_id)
	if not is_nan(restored):
		_expect(restored < light - 0.08, "实际画面恢复有限视野")
	_expect(routes.get_surface_count() == 0 and developer.get("_copies").is_empty(), "关闭时收回辅助路线和几何")
	_key(KEY_F1)
	_key(KEY_F1)
	_expect(filter.visible and target.solid_mesh.layers == original_layers, "连续切换后仍能完整还原")
	for node in main.find_children("*", "AudioStreamPlayer3D", true, false):
		(node as AudioStreamPlayer3D).stop()
	main.queue_free()
	await main.tree_exited
	await tree.process_frame
	print("开发者视图检查通过 %d 项，失败 %d 项" % [_passed, _failed])
	tree.quit(0 if _failed == 0 else 1)

func _click(at: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.global_position = at
	event.pressed = true
	get_window().push_input(event)
	var release := event.duplicate() as InputEventMouseButton
	release.pressed = false
	get_window().push_input(release)

func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.physical_keycode = code
	get_window().push_input(event)

func _capture(kind: String) -> float:
	if DisplayServer.get_name() == "headless":
		await get_tree().process_frame
		return NAN
	await RenderingServer.frame_post_draw
	var image := get_window().get_texture().get_image()
	if image.get_width() > 1280:
		var height := roundi(1280.0 * image.get_height() / image.get_width())
		image.resize(1280, height, Image.INTERPOLATE_BILINEAR)
	image.save_png("res://.godot/v32_dev_%s.png" % kind)
	var brightness := 0.0
	for x in range(1, 16):
		for y in range(1, 10):
			brightness += image.get_pixel(floori(image.get_width() * x / 16.0),
				floori(image.get_height() * y / 10.0)).get_luminance()
	return brightness / 135.0

func _expect(ok: bool, description: String) -> void:
	if ok:
		_passed += 1
		print("通过：", description)
	else:
		_failed += 1
		push_error("失败：" + description)
