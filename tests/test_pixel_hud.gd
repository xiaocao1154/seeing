extends Node

const UI := preload("res://scripts/ui/pixel_ui.gd")
var errors := 0
var count := 0

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	call_deferred("_run")

func check(ok: bool, what: String) -> void:
	count += 1
	if not ok:
		push_error(what)
		errors += 1

func wait_for(seconds: float) -> void:
	await get_tree().create_timer(seconds, true).timeout

func shot(id: String) -> void:
	await wait_for(0.25)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://.godot/hud_" + id + ".png")

func sound(panel: Node, cue: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var speaker := panel.get_node_or_null("InterfaceSound") as AudioStreamPlayer
	check(speaker != null and speaker.playing and speaker.stream == UI.SOUNDS[cue], "界面音效未触发 " + cue)

func _run() -> void:
	if not OS.get_user_data_dir().contains("seeing-v5-save"):
		get_tree().quit(2)
		return
	get_window().mode = Window.MODE_WINDOWED
	await get_tree().process_frame
	get_window().size = Vector2i(1280, 720)
	TlaInput.set_touch_enabled(false)
	TlaProgress.set_menu_options(0.85, 0, true, false)
	TlaProgress.set_menu_motion(true)
	if TlaProgress.larger_text:
		TlaProgress.toggle_larger_text()
	TlaProgress.select(17)
	TlaProgress.enter_level(17, true, true)
	var game := preload("res://scenes/main.tscn").instantiate()
	add_child(game)
	await wait_for(1.6)
	var hud := get_tree().get_first_node_in_group("system_hud") as SystemHUD
	var pause := game.get_node("PauseMenu") as PauseMenu
	if pause.is_open():
		pause.close()
	var thought := game.find_child("ThoughtText",true,false) as Label
	check(thought != null and thought.get_theme_font("font") == UI.font(), "市场使用菜单像素字")
	check(hud._label.get_theme_font_size("font_size") == thought.get_theme_font_size("font_size"), "系统正文与心声同字号")
	await shot("market")
	hud._toggle_notes()
	sound(hud, "open")
	check(hud._page.modulate.a < 1, "打开记录有过渡")
	await shot("notes")
	check(hud._notes_close.has_focus() and hud._page.modulate.a > 0.99, "记录页能暂停并聚焦返回")
	hud._toggle_notes()
	sound(hud, "close")
	check(pause.open(), "关内能暂停")
	sound(pause, "open")
	await shot("pause")
	check(pause._list.get_child(0).has_focus(), "默认焦点在继续")
	pause._list.get_child(1).grab_focus()
	sound(pause, "move")
	pause._show_settings()
	await shot("settings")
	check(pause._camera_motion_button.has_focus(), "设置第一项可操作")
	pause.close()
	var player := game.get("_player") as FirstPersonPlayer
	check(player.checklist != null, "周六可查看清单")
	if player.checklist != null:
		player.checklist.toggle_card()
		sound(player.checklist, "paper")
		await shot("card")
		check(not game.find_child("ContextPrompt", true, false).visible, "清单与交互提示互斥")
		player.checklist.close_card()
	TlaProgress.toggle_larger_text()
	TlaProgress.set_menu_motion(false)
	TlaInput.set_touch_enabled(true)
	get_window().size = Vector2i(844,390)
	await shot("touch")
	check(thought.get_theme_font_size("font_size") > 18, "触屏大字有效")
	hud._toggle_notes()
	check(hud._page.modulate.a == 1, "关闭动效后记录立即显示")
	await shot("touch_notes")
	check(get_viewport().get_visible_rect().encloses(hud._page.get_global_rect()), "记录留在屏内")
	hud._toggle_notes()
	pause.open()
	pause._show_settings()
	await shot("touch_settings")
	check(pause._settings.size.x <= pause._scroll.size.x, "设置没有横向裁剪")
	pause.close()
	TlaProgress.set_menu_options(0,0,false,false)
	hud._toggle_notes()
	var effect := hud.get_node_or_null("InterfaceSound") as AudioStreamPlayer
	check(effect == null or not effect.playing, "关掉界面音效后不播放")
	hud._toggle_notes()
	check(UI.font() == TlaFont.cjk(), "清晰字体回退")
	TlaProgress.set_menu_options(0.85,0,true,false)
	TlaProgress.set_menu_motion(true)
	TlaProgress.toggle_larger_text()
	print("像素界面检查 %d 项，失败 %d 项" % [count,errors])
	get_tree().quit(1 if errors else 0)
