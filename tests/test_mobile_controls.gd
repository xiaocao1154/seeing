extends Node3D

const Pad := preload("res://scripts/ui/touch_controls.gd")
const Community := preload("res://scripts/community/neighborhood_level.gd")

var _player: FirstPersonPlayer
var _level: NeighborhoodLevel
var _hud: SystemHUD
var _pad: Pad
var _pause: PauseMenu
var _pass := 0
var _fail := 0
var _story := ""
var _strikes: Array[bool] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_run")

func _run() -> void:
	var desired := Vector2i(844, 390)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--touch-size="):
			var pieces := arg.trim_prefix("--touch-size=").split("x")
			desired = Vector2i(int(pieces[0]), int(pieces[1]))
	if DisplayServer.get_name() != "headless":
		get_window().mode = Window.MODE_WINDOWED
		await get_tree().process_frame
	get_window().size = desired
	await get_tree().process_frame
	var actual := Node3D.new()
	actual.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(actual)
	TlaInput.set_touch_enabled(false)
	TlaEvents.story_line.connect(func(text: String, _seconds: float) -> void: _story = text)
	TlaEvents.strike_hit.connect(func(_at: Vector3, _normal: Vector3, _body: Object, heavy: bool) -> void: _strikes.append(heavy))
	_player = (load("res://scenes/player.tscn") as PackedScene).instantiate() as FirstPersonPlayer
	actual.add_child(_player)
	_level = Community.new(17)
	actual.add_child(_level)
	_level.build()
	_player.global_position = _level.start
	_player.rotation.y = -PI * 0.5
	_hud = SystemHUD.new()
	_hud.street_mode = true
	_hud.show_goal_banner = false
	actual.add_child(_hud)
	_level.perception.hud = _hud
	_pause = PauseMenu.new()
	actual.add_child(_pause)
	_pad = Pad.new()
	actual.add_child(_pad)
	_pad.setup(_player, 17)
	await _frames(8)
	_expect(not _pad.visible, "桌面初始不显示触控层")
	TlaInput.set_touch_enabled(true)
	await _frames(4)
	_expect(_pad.visible and _pad._zones.has(&"place"), "无须重进关卡即可打开手机控制")
	var frame := get_viewport().get_visible_rect()
	print("触控实际视口 ", frame.size)
	_expect(get_window().size == desired, "窗口按横屏指定尺寸运行")
	_check_zones(frame, "常态")
	_expect(not _pad._zones.has(&"reposition") and not _pad._zones.has(&"checklist_equip"), "常态不铺满额外动作")
	await _capture("start")
	_press(&"place")
	_expect(_level._took_document and _level.remaining > 0.0, "触屏互动能在社区实际拿到资料并计时")
	await _frames(3)
	var before_recheck := _level.remaining
	_press(&"place")
	_expect(_level._selected.get("hint") == "核对资料和预约" and _story.contains("登记还剩") and _level.remaining <= before_recheck, "拿过资料后能核对时间，重复触摸不会重置预约")
	_press(&"tap")
	_expect(_strikes.size() == 1 and not _strikes[0], "触屏轻敲一次")
	_press(&"more")
	_story = ""
	_press(&"recall")
	_expect(not _story.is_empty() and not _pad._more, "回想会获取实际任务并回到基本键")
	await _movement()
	await _hands()
	await _checklist()
	await _interruption()
	await _mode_switch()
	print("手机触控检查通过 %d 项，失败 %d 项" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)

func _check_zones(rect: Rect2, state: String) -> void:
	var valid := true
	var seen: Array[Rect2] = []
	for name in _pad._zones:
		var zone: Rect2 = _pad._zones[name]
		valid = valid and rect.encloses(zone)
		for other in seen:
			valid = valid and not zone.intersects(other)
		seen.append(zone)
	_expect(valid, state + "触摸区域都在屏内，不重叠")

func _movement() -> void:
	_player.global_position = Vector3(29.0, 0.1, 24.0)
	_player.rotation.y = -PI * 0.5
	await _frames(6)
	var center := _pad._stick_center
	var radius := _pad._stick_radius
	var still := _player.global_position
	_touch(2, center)
	_drag(2, center + Vector2.UP * radius * 0.08)
	await _frames(4)
	var offset := _player.global_position - still
	_expect(not Input.is_action_pressed("move_up") and Vector2(offset.x, offset.z).length() < 0.025, "摇杆中心轻微晃动不误走")
	_drag(2, center + Vector2.UP * radius * 0.46)
	await _frames(7)
	var slow := _player.velocity.length()
	_drag(2, center + Vector2.UP * radius)
	await _frames(10)
	_expect(_player.global_position.x > still.x + 0.15 and _player.velocity.length() > slow and slow > 0.05, "轻推能小步靠近，用力推才正常走")
	_drag(2, center + Vector2.UP * radius * 1.32)
	await _frames(6)
	_expect(_player._sprinting, "外圈能在社区快走")
	var start_yaw := _player.rotation.y
	var start_pitch := _player.head_camera.rotation.x
	var pad := _center(&"sweep")
	_touch(4, pad)
	_drag(4, pad + Vector2(23, -17))
	await _frames(5)
	_expect(_player._action_state == &"sweep" and Input.is_action_pressed("move_up") and not _player._sprinting,
		"左手走、右手扫探会放慢脚步")
	_expect(_player.rotation.y < start_yaw - 0.02 and _player.head_camera.rotation.x > start_pitch + 0.02,
		"扫探同一手指滑动能转头")
	_drag(4, _center(&"place"))
	_expect(not Input.is_action_pressed("place") and Input.is_action_pressed("sweep"),
		"按住扫探滑过互动区不误触")
	_touch(4, pad, false, true)
	_expect(Input.is_action_pressed("move_up") and not Input.is_action_pressed("sweep"),
		"手指被系统取消，只松开自己的动作")
	_touch(4, _center(&"trail"))
	await _frames(4)
	_expect(_player._action_state == &"trail", "按住摸探会进入扶边状态")
	_touch(6, _center(&"listen"))
	_touch(4, pad, false)
	await _frames(5)
	_expect(_player.listening and not Input.is_action_pressed("trail"), "专注聆听接过摸探，旧手指抬起不会松开聆听")
	_touch(2, center, false)
	_touch(6, _center(&"listen"), false)
	await _frames(8)
	_expect(not _player.listening and not Input.is_action_pressed("move_up"), "松开两指能停下、结束专注")
	var free := get_viewport().get_visible_rect().size * Vector2(0.69, 0.42)
	start_yaw = _player.rotation.y
	_touch(1, free)
	_drag(1, free - Vector2(32, 0))
	_touch(1, free, false)
	_expect(_player.rotation.y > start_yaw and _strikes.size() == 1, "空白处可独立转头，不消耗盲杖")
	while Time.get_ticks_msec() < _player._next_strike_msec:
		await get_tree().process_frame
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	mouse.device = -1
	get_window().push_input(mouse, true)
	_expect(_strikes.size() == 1, "模拟鼠标点击不会变成额外的一敲")
	_press(&"heavy_tap")
	_expect(_strikes.size() == 2 and _strikes.back(), "重敲仍经真实盲杖信号")

func _hands() -> void:
	_press(&"more")
	_expect(not _pad._zones.has(&"stow_bag") and not _pad._zones.has(&"reposition"), "没有袋子和特殊事件时隐去对应动作")
	_touch(2, _center(&"upper_guard"))
	await _frames(4)
	_expect(_player.guarding, "更多里按住护身会实际抬臂")
	_touch(2, _center(&"upper_guard"), false)
	await _frames(4)
	_player.set_shopping_bag(true)
	await _frames(3)
	_expect(_pad._zones.has(&"stow_bag"), "提袋后才显示收袋")
	_press(&"checklist_equip")
	_expect(_player.bag_in_hand() and not _player.checklist_open(), "提袋状态不会偷偷帮玩家腾手")
	if not _pad._more:
		_press(&"more")
	_press(&"stow_bag")
	_expect(_player.bag_stowed and not _player.bag_in_hand(), "收袋后手上空出来")
	_expect(_level._orientation.begin_detour(), "模拟确实遇到施工的状态")
	await _frames(4)
	_check_zones(get_viewport().get_visible_rect(), "特殊事件和购物袋同时出现时")
	await _capture("more")
	_press(&"reposition")
	_expect(_level._orientation._stage == Reorientation.Stage.REVIEW, "定位开始整理线索")
	_press(&"more")
	_press(&"reposition_cancel")
	_expect(_level._orientation._stage == Reorientation.Stage.UNCERTAIN, "暂放定位允许继续走")
	_press(&"more")
	_press(&"reposition")
	_press(&"more")
	_press(&"reposition")
	_expect(not _level._orientation.is_disoriented(), "能重新开始并确认定位")

func _checklist() -> void:
	_press(&"more")
	_press(&"checklist_equip")
	_expect(_player.checklist_open() and not _player.probe.visible, "一点清单就能打开并收起盲杖")
	if not _player.checklist_open():
		return
	_check_zones(get_viewport().get_visible_rect(), "清单打开时")
	var card := _player.checklist._card
	_expect(get_viewport().get_visible_rect().encloses(card.get_global_rect())
		and not card.get_global_rect().intersects(_pad._zones[&"checklist_equip"]), "放大的清单在屏内，不挡收起键")
	var center := _pad._stick_center
	var start_at := _player.global_position
	var yaw := _player.rotation.y
	var transform := card.get_global_transform()
	_touch(2, center)
	_drag(2, center - Vector2(0, 90))
	_touch(2, center, false)
	_touch(4, transform * Vector2(15, 36))
	_drag(4, transform * Vector2(209, 46))
	_touch(8, transform * Vector2(12, 87))
	_drag(8, transform * Vector2(209, 87))
	_touch(8, center, false)
	_expect(_player.checklist.remembered().contains("豆腐") and not _player.checklist.remembered().contains("叶菜"),
		"第一行能摸读，第二根手指不抢清单")
	_touch(4, center, false, true)
	await _frames(6)
	_expect(_player.checklist._touch_index == -1, "系统取消触读时不留下手指")
	_touch(5, transform * Vector2(14, 87))
	_drag(5, transform * Vector2(210, 80))
	await _frames(3)
	_expect(_player.checklist.remembered().contains("豆腐和一份叶菜"), "另一根手指可继续滑过第二行")
	_expect(_player.global_position.distance_to(start_at) < 0.035 and is_equal_approx(_player.rotation.y, yaw) and _strikes.size() == 2,
		"摸读不会走、转头或敲杖")
	await _capture("reading")
	_press(&"ui_cancel")
	_expect(get_tree().paused and _player.checklist._touch_index == -1 and not _pad.visible, "暂停会隐藏移动键并取消触读")
	_pause.close()
	await _frames(3)
	_expect(_player.checklist_open() and _pad.visible, "继续仍在清单里")
	_press(&"checklist_equip")
	_expect(not _player.checklist_selected() and _player.probe.visible and _pad._zones.has(&"tap"), "收起清单一次恢复盲杖")

func _interruption() -> void:
	var direction := _pad._stick_center + Vector2.UP * _pad._stick_radius
	_touch(1, direction)
	_touch(2, _center(&"listen"))
	_press(&"ui_cancel")
	_expect(get_tree().paused and _pad._owners.is_empty() and not Input.is_action_pressed("listen")
		and not Input.is_action_pressed("move_up"), "暂停立即松开摇杆和聆听")
	_pause.close()
	await _frames(3)
	_drag(1, direction)
	_expect(not Input.is_action_pressed("move_up"), "取消暂停后旧手势不自动恢复")
	_touch(1, direction)
	_pad.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _frames(3)
	_expect(not Input.is_action_pressed("move_up") and _pad._owners.is_empty(), "切到后台不残留方向")
	_touch(1, direction)
	_pad._on_resize()
	_expect(not Input.is_action_pressed("move_up") and _pad._owners.is_empty(), "旋转屏幕时释放旧摇杆")
	_touch(1, direction)
	_press(&"more")
	_press(&"notes")
	_expect(_hud.notes_open() and not _pad.visible and not Input.is_action_pressed("move_up"), "记录页可打开并让出全部触摸")
	if _hud.notes_open():
		var before := _level.remaining
		await _frames(5)
		_expect(get_tree().paused and is_equal_approx(before, _level.remaining), "查看记录不偷走预约时间")
		_expect(get_viewport().get_visible_rect().encloses(_hud._notes_close.get_global_rect()), "记录关闭键在屏内")
		_expect(_hud._notes_scroll.get_v_scroll_bar().max_value > _hud._notes_scroll.size.y, "记录过长能翻到最后一条")
		await _capture("notes")
		_hud._notes_close.pressed.emit()
	await _frames(3)
	_expect(not _hud.notes_open() and not get_tree().paused and _pad.visible, "回到游戏按钮能恢复触控")
	_expect(TlaInput.prompt("按 E 问，按住 Q 听，Shift+V 暂放").contains("「互动」") and not TlaInput.prompt("按 F 回想").contains("F"), "手机提示使用屏幕上的键名")
	_touch(1, direction)
	_player.set_physics_process(false)
	await _frames(3)
	_expect(not _pad.visible and not Input.is_action_pressed("move_up"), "剧情冻结后自动松键并让出画面")
	_player.set_physics_process(true)
	await _frames(3)
	_expect(_pad.visible and not Input.is_action_pressed("move_up"), "剧情后恢复按钮但不自动走")

func _mode_switch() -> void:
	_touch(2, _center(&"sweep"))
	Input.action_press("move_left")
	TlaInput.set_touch_enabled(false)
	_expect(not _pad.visible and not Input.is_action_pressed("sweep") and Input.is_action_pressed("move_left"),
		"关闭手机控制不清除键盘输入")
	Input.action_release("move_left")
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(42, 0)
	var yaw := _player.rotation.y
	get_window().push_input(motion, true)
	_expect(_player.rotation.y < yaw, "切回键鼠能立即转头")
	TlaInput.set_touch_enabled(true)
	_expect(_pad.visible, "用户能重新打开触控")
	_touch(5, _center(&"sweep"))
	_pad.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_expect(not Input.is_action_pressed("sweep"), "场景离开不留下按键")

func _capture(name: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture") or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := "res://.godot/v5-touch-%dx%d-%s.png" % [image.get_width(), image.get_height(), name]
	_expect(image.save_png(path) == OK, "保存触控实景 " + path)

func _touch(index: int, position: Vector2, pressed := true, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = pressed
	event.canceled = canceled
	get_window().push_input(event, true)

func _drag(index: int, position: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = position
	get_window().push_input(event, true)

func _center(action: StringName) -> Vector2:
	if not _pad._zones.has(action):
		_expect(false, "当前没有这个按钮 %s" % action)
		return Vector2.ZERO
	return (_pad._zones[action] as Rect2).get_center()

func _press(action: StringName) -> void:
	var point := _center(action)
	_touch(7, point)
	_touch(7, point, false)

func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame

func _expect(ok: bool, description: String) -> void:
	if ok:
		_pass += 1
		print("通过 ", description)
	else:
		_fail += 1
		push_error("失败 " + description)
