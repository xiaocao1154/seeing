extends Node

const Guide := preload("res://scripts/ui/field_guide.gd")
var failures := 0
var checks := 0

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	call_deferred("_run")

func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		get_window().push_input(e, true)

func frame(n := 6) -> void:
	for i in n:
		await get_tree().process_frame

func snap(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await get_tree().create_timer(0.32).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://.godot/v1_" + name + ".png")

func _run() -> void:
	if not OS.get_user_data_dir().contains("seeing-v5-save-"):
		get_tree().quit(2)
		return
	if DisplayServer.get_name() != "headless":
		get_window().mode = Window.MODE_WINDOWED
		await frame(2)
	get_window().size = Vector2i(1280, 720)
	TlaInput.set_touch_enabled(false)
	TlaProgress.select(17)
	TlaProgress.enter_level(17, true, true)
	var game := preload("res://scenes/main.tscn").instantiate()
	# 测试脚本保持运行，游戏本身和正常主场景一样暂停。
	game.process_mode = PROCESS_MODE_PAUSABLE
	add_child(game)
	await frame(60)
	var pause := game.get_node("PauseMenu") as PauseMenu
	var level := get_tree().get_first_node_in_group("life_levels") as NeighborhoodLevel
	if pause.is_open():
		pause.close()
	expect(InputMap.has_action("field_guide"), "缺少操作页绑定")
	expect(str(Guide.rows(1,false)).contains("铃") and not str(Guide.rows(1,false)).contains("值班台"), "章节说明未区分市场")
	key(KEY_E)
	await frame(8)
	expect(level._took_document, "玩家要能先拿资料")
	var left := level.remaining
	key(KEY_I)
	await frame(20)
	expect(pause.is_open() and pause._guide.is_visible_in_tree(), "I 直接打开本关指南")
	expect(is_equal_approx(level.remaining, left), "查操作不消耗预约时间")
	expect(pause._back.has_focus(), "可以键盘返回")
	await snap("guide")
	key(KEY_PAGEDOWN)
	await frame()
	expect(pause._scroll.scroll_vertical > 0, "翻到后半页")
	key(KEY_I)
	await frame()
	expect(not get_tree().paused and level.remaining < left, "I 一键继续，计时恢复")
	key(KEY_M)
	await frame()
	expect(pause.is_open() and pause._exit_button.has_focus(), "M 提示退出，不清空本关")
	key(KEY_ESCAPE)
	await frame()
	expect(not pause.is_open() and level._took_document, "取消退出保留进度")
	var hud := get_tree().get_first_node_in_group("system_hud") as SystemHUD
	hud._toggle_notes()
	key(KEY_I)
	await frame()
	expect(hud.notes_open() and not pause.is_open(), "记录本不会被指南抢走")
	hud._toggle_notes()
	TlaInput.set_touch_enabled(true)
	get_window().size = Vector2i(844,390)
	await frame(10)
	pause.open()
	await frame(10)
	expect(pause._panel.get_global_rect().encloses(pause._exit_button.get_global_rect()), "窄屏五个按钮全部可用")
	await snap("touch_pause")
	(pause._list.get_child(2) as Button).pressed.emit()
	await frame(10)
	expect(pause._guide.visible and str(Guide.rows(17,true)).contains("摇杆") and not str(Guide.rows(17,true)).contains("Shift"), "触屏用摇杆说明")
	await snap("touch_guide")
	pause._back.pressed.emit()
	await frame()
	expect(pause._list.visible and get_tree().paused, "从暂停打开后返回暂停")
	pause.close()
	print("本关操作检查 %d 项，失败 %d 项" % [checks, failures])
	get_tree().quit(1 if failures else 0)
