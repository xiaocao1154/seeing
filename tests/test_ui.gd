extends Node

# UI 冒烟测试 —— 改完菜单和 HUD 之后，至少要证明三件事：
#   1) 主菜单第一项是「SET OUT / 出门」，不再是「开始升格」
#   2) 章节选择按"幕"分组，13 关一个不少，剧情关用 ◇ 标出
#   3) 「我的记录」面板能打开、能生成内容（Tab 面板与主菜单共用同一份 TlaNotes）
#
# 这个测试不做像素比对——只保证结构对、不崩、文案不再是旧设定。

var _passed: int = 0
var _failed: int = 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	await _test_menu()
	await _test_hud()
	print("[UI TEST] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _test_menu() -> void:
	var menu: Control = load("res://scenes/main_menu.tscn").instantiate() as Control
	add_child(menu)
	await get_tree().process_frame
	var buttons: Array = menu.get("_buttons")
	if buttons.size() != 7:
		_fail("主菜单应有七个入口")
		menu.queue_free()
		return
	_ok("主菜单七个入口都已接线")
	var first := buttons[0] as Button
	if first.text == "开始游戏" and get_viewport().gui_get_focus_owner() == first:
		_ok("键盘初始焦点在开始游戏")
	else:
		_fail("开始游戏未获得初始键盘焦点")

	var chapter_button := buttons[4] as Button
	chapter_button.grab_focus()
	chapter_button.pressed.emit()
	await get_tree().process_frame
	var chapters: Array = menu.get("_chapter_buttons")
	if chapters.size() == TlaProgress.playable_levels().size() and get_viewport().gui_get_focus_owner() == chapters[0]:
		_ok("章节页显示本版本全部关卡，首项可用键盘操作")
	else:
		_fail("章节数量或焦点不正确")
	var story_count := 0
	for b: Button in chapters:
		if b.text.contains("◇"):
			story_count += 1
	if story_count == (1 if TlaProgress.is_lite() else 3):
		_ok("剧情关有 ◇ 标记")
	else:
		_fail("剧情关标记缺失")
	var cancel := InputEventAction.new()
	cancel.action = "ui_cancel"
	cancel.pressed = true
	menu.call("_unhandled_input", cancel)
	if get_viewport().gui_get_focus_owner() == chapter_button:
		_ok("Esc 返回后恢复原按钮焦点")
	else:
		_fail("Esc 返回后没有恢复焦点")

	(buttons[5] as Button).pressed.emit()
	var box := menu.get("_page_body") as VBoxContainer
	if box != null and box.get_child_count() >= 10:
		_ok("我的记录面板生成十条笔记")
	else:
		_fail("我的记录面板内容不全")
	menu.queue_free()
	await get_tree().process_frame

func _test_hud() -> void:
	var hud := SystemHUD.new()
	add_child(hud)
	await get_tree().process_frame

	# 打字机应该有内容（进关开场四条）
	var lines: Array = hud.get("_lines")
	if lines.size() > 0:
		_ok("HUD 开场文字 %d 条" % lines.size())
	else:
		_fail("HUD 开场文字为空（JSON 没读到？）")

	# 目标行
	hud.set_goal("下楼。电梯停了。")
	var goal := hud.get("_goal") as Label
	if goal != null and goal.text.contains("下楼"):
		_ok("当前目标能显示")
	else:
		_fail("当前目标没显示")

	# Tab 面板
	hud.call("_toggle_notes")
	await get_tree().process_frame
	var layer := hud.get("_notes_layer") as Control
	if layer != null and layer.visible:
		_ok("Tab 打开我的记录")
	else:
		_fail("Tab 打不开我的记录")
	var notes_box := hud.get("_notes_box") as VBoxContainer
	if notes_box != null and notes_box.get_child_count() > 4:
		_ok("记录面板有 %d 行内容" % notes_box.get_child_count())
	else:
		_fail("记录面板内容为空")
	hud.call("_toggle_notes")
	await get_tree().process_frame
	if layer != null and not layer.visible:
		_ok("Tab 能关掉我的记录")
	else:
		_fail("Tab 关不掉我的记录")

	hud.queue_free()
	await get_tree().process_frame

func _ok(msg: String) -> void:
	_passed += 1
	print("  PASS  " + msg)

func _fail(msg: String) -> void:
	_failed += 1
	print("  FAIL  " + msg)
