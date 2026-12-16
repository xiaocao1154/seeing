extends Node

var _passed := 0
var _failed := 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var root := get_window()
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	var hud := SystemHUD.new()
	hud.street_mode = true
	add_child(hud)
	var player := (load("res://scenes/player.tscn") as PackedScene).instantiate() as FirstPersonPlayer
	add_child(player)
	var street := StreetPerception.new()
	street.player = player
	street.hud = hud
	add_child(street)
	var screen := street.get_node("StreetHUD")
	var thought := screen.find_child("ThoughtText", true, false) as Label
	var brain := screen.find_child("BrainMark", true, false) as Control
	var row := screen.find_child("ThoughtRow", true, false) as Control
	var prompt := screen.find_child("ContextPrompt", true, false) as Control
	var key := screen.find_child("ContextKey", true, false) as Label
	var action := screen.find_child("ContextAction", true, false) as Label
	_expect(not prompt.visible and hud.get_node_or_null("PlaytestHint") == null,
		"社区没有常驻按键列表，空闲时隐藏交互提示")
	_expect(brain.size.x >= 39.0 and brain.get_global_rect().position.x >= thought.get_global_rect().end.x,
		"大号大脑标识在文字右侧")
	_expect(thought.mouse_filter == Control.MOUSE_FILTER_IGNORE and prompt.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"提示不拦截视角和交互输入")
	street.set("_initial", 0.0)
	street.set_thought("先沿盲道去健康中心，到了门口要摸门牌。")
	street.set_prompt("E  摸读健康中心门牌")
	await get_tree().create_timer(0.34).timeout
	_expect(thought.text.contains("健康中心") and row.modulate.a > 0.8, "正常心声通过原感知系统显示")
	_expect(prompt.visible and key.text == "E" and action.text == "摸读健康中心门牌"
		and prompt.size.x > action.get_theme_font_size("font_size") * 8.0
		and prompt.size.y <= 50.0, "靠近交互时只显示一行实际动作")
	await _save_picture("wide")
	root.size = Vector2i(800, 500)
	await get_tree().create_timer(0.21).timeout
	street.set("_initial", 20.0)
	street.orientation_thought = func() -> String:
		return "刚才被挤得一时分不清方向。记得扶手在身边，市场底声在街对面。转一转，再按 Ｖ 感觉先往哪边走。"
	await get_tree().create_timer(0.34).timeout
	_expect(thought.text.begins_with("刚才被挤") and row.modulate.a > 0.8,
		"重定位心声可以在开场延迟内接管文字")
	_expect(thought.get_line_count() >= 2 and thought.get_global_rect().end.x < brain.get_global_rect().position.x
		and brain.get_global_rect().end.x <= root.size.x, "较窄窗口里长心声换行，图标不出界")
	await _save_picture("compact")
	hud.call("_toggle_notes")
	await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().process_frame
	_expect(not row.visible and not prompt.visible, "打开记录会隐藏心声和交互提示")
	hud.call("_toggle_notes")
	street.interruption = 1.0
	street.set_prompt("")
	await get_tree().create_timer(0.31).timeout
	_expect(row.modulate.a <= 0.1 and not prompt.visible, "注意力打断时心声暂时淡出")
	street.interruption = 0.0
	street.orientation_thought = Callable()
	street.set("_initial", 0.0)
	TlaEvents.tactile_feedback.emit("摸到了金属扶栏")
	await get_tree().create_timer(0.2).timeout
	var tactile := hud.get_node("ActionState") as Label
	_expect(tactile.text == "摸到了金属扶栏" and tactile.modulate.a > 0.9, "真实触觉反馈短暂出现")
	TlaInjury.set_realism(true)
	var injury := hud.get_node("InjuryPanel") as Label
	_expect(not injury.visible, "社区真实模式满状态不常驻显示身体读数")
	TlaInjury.leg = 55.0
	TlaInjury.states_changed.emit()
	_expect(injury.visible and injury.text.contains("55"), "受伤仍显示实际身体状态")
	print("社区界面验证通过 %d 项，失败 %d 项" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _save_picture(suffix: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://.godot/v4_street_hud_%s.png" % suffix)

func _expect(ok: bool, description: String) -> void:
	if ok:
		_passed += 1
		print("通过：", description)
	else:
		_failed += 1
		push_error("失败：" + description)
