extends Node

const MAIN := preload("res://scenes/main.tscn")
var _failures := 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	TlaProgress.selected_level = 14
	var game := MAIN.instantiate()
	game.process_mode = Node.PROCESS_MODE_PAUSABLE
	get_tree().root.add_child(game)
	get_tree().current_scene = game
	var level := get_tree().get_first_node_in_group("life_levels") as NeighborhoodLevel
	var menu := game.get_node_or_null("PauseMenu") as PauseMenu
	if level == null or menu == null:
		push_error("未找到普通日关卡或暂停菜单")
		get_tree().quit(1)
		return
	level._take_document()
	await get_tree().create_timer(0.12).timeout
	var before := level.remaining
	menu.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_expect(menu.is_open() and get_tree().paused and menu._title.text == "离开窗口，已暂停", "切出游戏进入暂停菜单")
	menu.notification(NOTIFICATION_APPLICATION_PAUSED)
	var before_return := level.remaining
	await get_tree().create_timer(0.20).timeout
	menu.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	_expect(menu.is_open() and is_equal_approx(level.remaining, before_return), "回到窗口也不自动续跑，预约倒计时不动")
	(menu._list.get_child(0) as Button).pressed.emit()
	await get_tree().create_timer(0.15).timeout
	_expect(not get_tree().paused and not menu.is_open() and level.remaining < before, "继续游戏后恢复预约倒计时")

	var hud: SystemHUD
	for child in game.get_children():
		if child is SystemHUD:
			hud = child
			break
	if hud != null:
		hud._toggle_notes()
		menu.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
		_expect(hud.notes_open() and get_tree().paused and not menu.is_open(), "切出时不覆盖已打开的记录本")
		hud._toggle_notes()
	else:
		_expect(false, "关卡需要有记录本")

	menu.notification(NOTIFICATION_APPLICATION_PAUSED)
	_expect(menu.is_open() and get_tree().paused, "移动端后台通知同样暂停")
	menu.close()
	TlaEvents.player_died.emit("test", "test")
	menu.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_expect(not menu.is_open() and not get_tree().paused, "死亡转场不允许再次暂停")
	await get_tree().create_timer(2.9).timeout
	var restarted := get_tree().current_scene
	var new_menu: PauseMenu
	if is_instance_valid(restarted):
		new_menu = restarted.get_node_or_null("PauseMenu") as PauseMenu
	_expect(new_menu != null and not new_menu.is_open() and not get_tree().paused, "重载后进入未暂停的新关卡")
	print("[BACKGROUND PAUSE] failures=%d" % _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _expect(passed: bool, detail: String) -> void:
	print(("[PASS] " if passed else "[FAIL] ") + detail)
	if not passed:
		_failures += 1
