extends Node

# 第一关从原出生点出发，连续走过窄廊，停在铃下。不可移动玩家坐标。
var failed := 0
var actions: Array[StringName] = []
var bell_lines := 0

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failed += 1
		push_error(label)
	else:
		print("通过 ", label)

func key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		get_window().push_input(e, true)

func frames(amount: int) -> void:
	for i in amount:
		await get_tree().physics_frame

func _run() -> void:
	if DisplayServer.get_name() != "headless":
		get_window().mode = Window.MODE_WINDOWED
		await frames(2)
		get_window().size = Vector2i(1280, 720)
	if not OS.get_user_data_dir().contains("seeing-v5-save-"):
		get_tree().quit(2)
		return
	TlaInput.set_touch_enabled(false)
	TlaProgress.set_realism(false)
	TlaProgress.select(1)
	var game := preload("res://scenes/main.tscn").instantiate()
	game.process_mode = PROCESS_MODE_PAUSABLE
	add_child(game)
	var p := game.get("_player") as FirstPersonPlayer
	var hud := get_tree().get_first_node_in_group("system_hud") as SystemHUD
	TlaEvents.action_changed.connect(func(action: StringName) -> void: actions.append(action))
	TlaEvents.story_line.connect(func(line: String, _duration: float) -> void:
		if line.contains("铃声"):
			bell_lines += 1)
	await frames(66)
	if game.get_node("PauseMenu").is_open():
		game.get_node("PauseMenu").close()
	key(KEY_E)
	check(bell_lines == 0, "入口不能远程摇铃")
	Input.action_press("move_up")
	Input.action_press("sprint")
	for i in 260:
		await get_tree().physics_frame
		if p.global_position.x > 15.4:
			break
	Input.action_press("brake")
	await frames(14)
	Input.action_release("move_up")
	Input.action_release("sprint")
	Input.action_release("brake")
	check(absf(p.global_position.x - 17) < 1.95 and absf(p.velocity.x) < 0.05, "从家门跑到铃室并刹停")
	check(actions.has(&"sprint") and actions.has(&"brake"), "实际跑停两种反馈")
	check(hud._action.text.contains("拉绳"), "停稳时保留拉绳提示")
	key(KEY_E)
	key(KEY_E)
	await frames(44)
	check(bell_lines == 1, "连续按键只响一次")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://.godot/v1_first_bell.png")
	await frames(94)
	key(KEY_E)
	check(bell_lines == 2, "等回声结束后可以复听")
	print("第一关实走失败 %d 项，停在 %s" % [failed, p.global_position])
	get_tree().quit(1 if failed else 0)
