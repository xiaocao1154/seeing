extends Node

const Practice := preload("res://scripts/community/practice_level.gd")
var failed := 0
var checks := 0
var p: FirstPersonPlayer
var lesson: Practice
var pad: CanvasLayer
var game: Node
var mobile := false
var lines: Array[String] = []

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(label + (" " + str(p.position) if is_instance_valid(p) else ""))
	else:
		print("通过 ", label)

func hold(action: StringName, down: bool) -> void:
	if mobile:
		var finger := InputEventScreenTouch.new()
		finger.index = 2
		finger.position = pad._zones[action].get_center()
		finger.pressed = down
		get_window().push_input(finger, true)
	elif action == &"place":
		var key := InputEventKey.new()
		key.keycode = KEY_E
		key.physical_keycode = KEY_E
		key.pressed = down
		get_window().push_input(key, true)
	elif down:
		Input.action_press(action)
	else:
		Input.action_release(action)

func use() -> void:
	hold(&"place", true)
	hold(&"place", false)
	await frames(6)

func frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame

# 从场景原点出发，只通过移动、转身、感知动作和互动操作完成练习。
func walk(action: StringName, axis: int, target: float) -> void:
	var sign_dir := signf(target - p.position[axis])
	Input.action_press(action)
	for i in 225:
		await get_tree().physics_frame
		if sign_dir * (target - p.position[axis]) < 0.08:
			break
	Input.action_release(action)
	Input.action_press("brake")
	await frames(10)
	Input.action_release("brake")

func load_lesson(id: int) -> void:
	TlaProgress.select(id)
	TlaProgress.enter_level(id, true)
	game = preload("res://scenes/main.tscn").instantiate()
	game.process_mode = PROCESS_MODE_PAUSABLE
	add_child(game)
	await frames(68)
	if game.get_node("PauseMenu").is_open():
		game.get_node("PauseMenu").close()
	p = game._player
	pad = game.get_node("TouchControls")
	lesson = get_tree().get_first_node_in_group("life_levels") as Practice
	check(lesson.level_id == id and TlaProgress.playable_levels().has(id), "菜单和场景入口 %d" % id)
	check(TlaProgress.weekend and TlaProgress.resume_level == 17, "不挤掉周末存档")
	check(not TlaInjury.realism and TlaProgress.realism, "练习免伤，保留真实模式选项")
	await frames(4)

func _run() -> void:
	if not OS.get_user_data_dir().contains("seeing-v5-save-"):
		get_tree().quit(2)
		return
	mobile = OS.get_cmdline_user_args().has("--touch")
	TlaEvents.story_line.connect(func(s: String, _duration: float) -> void: lines.append(s))
	TlaInput.set_touch_enabled(mobile)
	TlaProgress.set_realism(true)
	TlaProgress.enter_level(17, true, true)
	var menu := preload("res://scenes/main_menu.tscn").instantiate()
	add_child(menu)
	await frames(6)
	menu._choose_day()
	for id in [21, 22]:
		var found := false
		for button in menu._chapter_buttons:
			if button.text == TlaProgress.level_title(id):
				found = true
		check(found, "今日菜单显示练习 %d" % id)
	menu.queue_free()
	await frames(4)
	await load_lesson(21)
	if mobile:
		check(TlaInput.prompt(lesson.information()).contains("护身") and TlaInput.prompt(lesson.thought_text()).contains("护身"), "触控提示护身")
	hold(&"upper_guard", true)
	await frames(10)
	check(not lesson.guarded, "空按不算接触")
	Input.action_press("move_up")
	await frames(110)
	Input.action_release("move_up")
	hold(&"upper_guard", false)
	check(lesson.guarded and p.position.x < 4, "护臂真正碰到横杆")
	if mobile:
		check(TlaInput.prompt(lesson.information()).contains("扫探") and TlaInput.prompt(lesson.thought_text()).contains("扫探"), "触控提示扫探")
	await walk("move_right", 2, 1.8)
	hold(&"sweep", true)
	await walk("move_up", 0, 6.3)
	await frames(60)
	hold(&"sweep", false)
	check(lesson.swept, "绕杆后杖尖实际扫到矮筐")
	await walk("move_right", 2, 3.2)
	await walk("move_up", 0, 9.3)
	await walk("move_left", 2, 0.0)
	await use()
	check(lesson.completed and TlaProgress.is_completed(21), "绕行后在收衣台完成")
	game.queue_free()
	await frames(4)
	await load_lesson(22)
	if mobile:
		check(TlaInput.prompt(lesson.information()).contains("互动") and TlaInput.prompt(lesson.thought_text()).contains("互动"), "触控提示互动")
	var side := lesson.double_side
	await walk("move_up", 0, 5.1)
	await walk("move_left" if side == 1 else "move_right", 2, -side * 1.9)
	await use()
	check(not lesson.has_bag and lines.back().contains("一个结"), "摸错可以重试")
	await walk("move_right" if side == 1 else "move_left", 2, side * 1.9)
	await use()
	check(not lesson.has_bag and lines.back().contains("两个结"), "摸出双结还需确认")
	await use()
	check(lesson.has_bag and not lesson.completed, "提袋不等于交付")
	await walk("move_left" if side == 1 else "move_right", 2, 0)
	Input.action_press("turn_right")
	for i in 180:
		await get_tree().physics_frame
		if p.global_basis.z.x > 0.9998:
			break
	Input.action_release("turn_right")
	await walk("move_up", 0, 2.45)
	await use()
	check(lesson.completed and TlaProgress.is_completed(22), "回到柜台交给姐姐")
	check(TlaProgress.weekend and TlaProgress.resume_level == 17, "结束仍可续玩周末")
	game.queue_free()
	await frames(320)
	print("生活练习 %d 项，失败 %d 项" % [checks, failed])
	get_tree().quit(1 if failed else 0)
