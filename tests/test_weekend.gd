extends Node

# 只检查菜单、存档和真实场景切换。各段任务的实际走法由 test_community_days 验证。
var passed := 0
var failed := 0
var lines: Array[String] = []

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	call_deferred("_run")

func _run() -> void:
	var tree := get_tree()
	if not OS.get_user_data_dir().contains("seeing-v5-save"):
		print("请将 APPDATA 指向独立的 seeing-v5-save 测试目录。")
		tree.quit(2)
		return
	TlaInput.set_touch_enabled(true)
	if DisplayServer.get_name() != "headless":
		get_window().mode = Window.MODE_WINDOWED
		await tree.process_frame
		get_window().size = Vector2i(844, 390)
	if OS.get_cmdline_user_args().has("--resume"):
		_check(TlaProgress.resume_level == 18 and TlaProgress.weekend, "新进程从第二段接回周末故事")
		_check(TlaProgress.larger_text and is_equal_approx(TlaConfig.perception.mouse_sensitivity, 0.0048), "新进程保留文字和灵敏度")
		_check(AudioServer.is_bus_mute(AudioServer.get_bus_index(AudioBus.BUS_AMB)) and not AudioServer.is_bus_mute(AudioServer.get_bus_index(AudioBus.BUS_WORLD)), "静音环境底声仍能听路口和车辆")
	else:
		_check(TlaProgress.next_community(18) == 19, "单独选修整前，仍可体验修整后")
		TlaProgress.enter_level(17, true)
		_check(TlaProgress.next_community(17) == -1 and TlaProgress.next_community(19) == -1, "单独选周六和修整后均不强制连玩")
	TlaEvents.story_line.connect(func(line: String, _secs: float) -> void: lines.append(line))
	tree.current_scene = null
	tree.change_scene_to_file("res://scenes/main_menu.tscn")
	await _frames(7)
	var menu = tree.current_scene
	await _shot("menu")
	var resume := OS.get_cmdline_user_args().has("--resume")
	if resume:
		menu._buttons[1].pressed.emit()
	else:
		for button: Button in menu._buttons:
			_check(get_viewport().get_visible_rect().encloses(button.get_global_rect()), "菜单在屏内 " + button.text)
		menu._credits()
		await _frames(4)
		_check(menu._page_title.text == "制作与致谢" and menu._page_body.get_child_count() >= 5, "能打开完整致谢")
		await _shot("credits")
		menu._close_page()
		menu._open_settings()
		await _frames(5)
		menu._page_body.get_node("Volume_ambience/Adjust").value = 0.0
		menu._page_body.get_node("Volume_look/Adjust").value = 1.5
		if not TlaProgress.larger_text:
			menu._page_body.get_child(5).pressed.emit()
		_check(TlaProgress.larger_text and is_equal_approx(TlaProgress.look_scale, 1.5), "主菜单设置即时生效")
		await _shot("settings")
		menu._close_page()
		menu._buttons[0].pressed.emit()
		await _frames(5)
		await _shot("days")
		var start: Button = menu._chapter_buttons.back()
		_check(start.text.contains("那些周末"), "开始游戏可选择连玩")
		start.pressed.emit()
	for id in ([18, 19, 20] if resume else [17]):
		var level := await _level(id)
		if not level:
			_check(false, "等待第 %d 段超时" % id)
			_done()
			return
		_check(TlaProgress.weekend and TlaProgress.resume_level == id, "周末进度与当前场景一致 %d" % id)
		_check(tree.current_scene.get_node("TouchControls").visible, "关内接入触控 %d" % id)
		await _shot("level-%d" % id)
		if id == 17:
			var pause := tree.current_scene.get_node("PauseMenu") as PauseMenu
			pause.open()
			await _frames(4)
			await _shot("pause")
			pause._show_settings()
			await _frames(4)
			_check(pause._settings.get_node("Volume_ambience/Adjust").value == 0.0, "暂停和主菜单共用音量")
			await _shot("adjust")
			pause.close()
		level.finish_task("任务切换测试")
		if id == 17:
			var second := await _level(18)
			_check(second != null and TlaProgress.resume_level == 18, "周六结束进入巷子，并保存下一段")
			_check(_heard("老周"), "周六结束交代送饭缘由")
	if resume:
		for i in 900:
			if tree.current_scene != null and tree.current_scene.scene_file_path.ends_with("main_menu.tscn"):
				break
			await tree.process_frame
		_check(_heard("给你留个座"), "修整后接上周日邀请")
		_check(tree.current_scene != null and tree.current_scene.scene_file_path.ends_with("main_menu.tscn"), "聚餐后回到主菜单")
		_check(not TlaProgress.weekend and TlaProgress.resume_level == 0 and TlaProgress.is_completed(20), "连玩结束清理续玩状态并保留完成记录")
	_done()

func _heard(fragment: String) -> bool:
	for line in lines:
		if line.contains(fragment):
			return true
	return false

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _level(id: int) -> NeighborhoodLevel:
	for i in 1450:
		var level := get_tree().get_first_node_in_group("life_levels") as NeighborhoodLevel
		if is_instance_valid(level) and level.level_id == id:
			await _frames(40)
			return level
		await get_tree().process_frame
	return null

func _shot(tag: String) -> void:
	if DisplayServer.get_name() != "headless" and OS.get_cmdline_user_args().has("--capture"):
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png("res://.godot/weekend-%s.png" % tag)

func _check(ok: bool, msg: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("通过 " if ok else "失败 ") + msg)

func _done() -> void:
	print("周末连玩检查通过 %d 项，失败 %d 项" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)
