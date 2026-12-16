extends Node3D

const MARKET_TOFU := Vector3(20.0, 0.51, -7.8)
const MARKET_VEG := Vector3(37.0, 0.51, -6.2)
const EXIT_TABLE := Vector3(47.0, 0.51, -4.0)

var _player: FirstPersonPlayer
var _market: Level32Builder
var _cards: BrailleChecklist
var _pause: PauseMenu
var _story := ""
var _strikes := 0
var _passed := 0
var _failed := 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	TlaEvents.story_line.connect(func(line: String, _seconds: float) -> void: _story = line)
	TlaEvents.strike_hit.connect(func(_point: Vector3, _normal: Vector3, _target: Object, _heavy: bool) -> void:
		_strikes += 1)
	_player = (load("res://scenes/player.tscn") as PackedScene).instantiate() as FirstPersonPlayer
	add_child(_player)
	_market = Level32Builder.new()
	add_child(_market)
	_market.build()
	_pause = PauseMenu.new()
	add_child(_pause)
	_player.position = _market.start
	_player.rotation.y = -PI * 0.5
	_cards = _player.checklist
	await _wait()
	_expect(not _player.checklist_open() and _player.probe.visible, "进市场默认手持盲杖")
	_mouse(MOUSE_BUTTON_RIGHT, true)
	_mouse(MOUSE_BUTTON_RIGHT, false)
	_expect(_strikes > 0 and not _player.checklist_open(), "手持盲杖时右键仍然重敲")
	_check_people_route()
	await _read_list()
	await _shopping()
	print("市场物品与清单检查通过 %d 项，失败 %d 项" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _read_list() -> void:
	var previous := _strikes
	_key(KEY_G)
	_mouse(MOUSE_BUTTON_RIGHT, true)
	_mouse(MOUSE_BUTTON_RIGHT, false)
	_expect(_player.checklist_open() and not _player.probe.visible, "G 换清单，右键打开")
	var start_at := _player.global_position
	var start_yaw := _player.rotation.y
	Input.action_press("move_up")
	_motion(Vector2(150.0, 0.0), false)
	await _wait()
	Input.action_release("move_up")
	var moved := _player.global_position - start_at
	_expect(Vector2(moved.x, moved.z).length() < 0.025 and is_equal_approx(_player.rotation.y, start_yaw),
		"摸读锁住水平走动和转向，重力照常作用")
	_key(KEY_ESCAPE)
	_expect(get_tree().paused and _pause.is_open(), "摸读时 Esc 仍能打开暂停菜单")
	_key(KEY_ESCAPE)
	_expect(not get_tree().paused and _player.checklist_open(), "退出暂停后回到清单")
	_expect(_cards.remembered().is_empty(), "未按住左键的鼠标移动读不出清单")
	_mouse(MOUSE_BUTTON_LEFT, true)
	_motion(Vector2(149.0, 0.0), true)
	_expect(_cards.remembered().contains("豆腐") and not _cards.remembered().contains("叶菜"),
		"实际左键扫过第一行只想起已读内容")
	_motion(Vector2(0.0, BrailleChecklist.ROW_STEP), true)
	_motion(Vector2(-160.0, 0.0), true)
	_motion(Vector2(199.0, 0.0), true)
	_mouse(MOUSE_BUTTON_LEFT, false)
	_expect(_market.thought_text() == "清单：豆腐和一份叶菜。" and _strikes == previous,
		"再摸第二行更新右上心声，鼠标全程没有敲杖")
	_expect(_market.perception.interrupt(_player.global_position), "附近的强干扰触发注意力打断")
	await _wait()
	_expect(_cards.remembered().contains("有点记不清"), "打断会暂时影响回想")
	_cards.update_memory(BrailleChecklist.DISTRACTION_TIME + 0.1)
	_expect(_cards.remembered().contains("豆腐和一份叶菜"), "短暂干扰结束后能回想")
	_cards.update_memory(BrailleChecklist.MEMORY_HOLD + 0.1)
	_expect(_cards.remembered().is_empty(), "无重读时记忆会慢慢失效")
	_mouse(MOUSE_BUTTON_RIGHT, true)
	_mouse(MOUSE_BUTTON_RIGHT, false)
	_expect(not _player.checklist_open(), "手持清单时右键可以收起")
	_key(KEY_G)
	_expect(_player.probe.visible, "切回盲杖后恢复原来的使用状态")
	_motion(Vector2(8.0, 0.0), false)
	_expect(not is_equal_approx(_player.rotation.y, start_yaw), "切回盲杖后鼠标可以转向")
	var start_walk := _player.global_position
	Input.action_press("move_up")
	await _wait()
	Input.action_release("move_up")
	var walked := _player.global_position - start_walk
	_expect(Vector2(walked.x, walked.z).length() > 0.025, "切回盲杖后恢复步行")

func _shopping() -> void:
	await _approach(MARKET_TOFU)
	Input.action_press("trail")
	await _wait()
	Input.action_release("trail")
	_expect(_story.contains("包装接缝") and not _story.contains("豆腐"), "C 接触食材时只给触感")
	_key(KEY_G)
	_mouse(MOUSE_BUTTON_RIGHT, true)
	_mouse(MOUSE_BUTTON_RIGHT, false)
	_key(KEY_E)
	_expect(_market.get("_counter_stage").is_empty(), "清单打开时 E 不会同时操作摊位")
	_key(KEY_G)
	_key(KEY_E)
	_expect(_story.contains("包装接缝") and not _story.contains("豆腐"), "第一次 E 不凭空确认身份")
	_key(KEY_E)
	_expect(_story.contains("摊主：豆腐 4 元") and _market.cash == 12, "第二次 E 向摊主确认身份和报价")
	_key(KEY_E)
	_expect(_market.cash == 8 and _market.inventory.get(&"tofu") == "豆腐", "第三次 E 付款并实际接货")
	await _approach(MARKET_VEG)
	for i in range(3):
		_key(KEY_E)
	_expect(_market.cash == 3 and _market.inventory.has(&"vegetable"), "保持实际市场购物路线，买齐菜和豆腐")
	await _approach(Level32Builder.TEMP_TABLE_AT)
	_key(KEY_E)
	_expect(_market.cash == 3 and not _market.inventory.has(&"tofu"), "在桌边暂放已购豆腐，余额不变化")
	Input.action_press("trail")
	await _wait()
	Input.action_release("trail")
	_expect(_story.contains("包装接缝"), "暂放后可以用 C 再检查实物")
	await _approach(EXIT_TABLE)
	_key(KEY_E)
	_expect(not _market.completed and _story.contains("暂放台"), "暂放物品未取回时无法交付")
	await _approach(Level32Builder.TEMP_TABLE_AT)
	_key(KEY_E)
	_expect(_market.inventory.has(&"tofu") and _market.cash == 3, "E 能拿回已付钱的商品且不重复扣款")
	await _approach(EXIT_TABLE)
	_key(KEY_E)
	_expect(_market.completed and _cards.remembered().is_empty(), "记忆过期也能完成真实任务")

func _check_people_route() -> void:
	var crowder: CrowdWalker
	for node in get_tree().get_nodes_in_group("crowd_walkers"):
		if node is CrowdWalker and is_equal_approx(node.travel_from.x, 14.0):
			crowder = node
			break
	if crowder == null:
		_expect(false, "找到市场里触发偶发事件的真实行人")
		return
	var box := BoxShape3D.new()
	box.size = Vector3(0.55, 1.8, 0.55)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.collision_mask = 1
	query.exclude = [_player.get_rid()]
	query.transform = Transform3D(Basis.IDENTITY, crowder.travel_from + Vector3.UP * 0.92)
	query.motion = crowder.travel_to - crowder.travel_from
	var sweep := get_world_3d().direct_space_state.cast_motion(query)
	_expect(sweep.size() == 2 and sweep[0] > 0.999, "按实际行人身体扫完整条路，路线不穿空筐")

func _approach(target: Vector3) -> void:
	_player.position = Vector3(target.x - 1.04, 0.025, target.z)
	_player.velocity = Vector3.ZERO
	_player.rotation.y = -PI * 0.5
	await _wait()

func _wait() -> void:
	for i in range(5):
		await get_tree().physics_frame

func _mouse(button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	get_viewport().push_input(event)

func _motion(relative: Vector2, dragging: bool) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = relative
	if dragging:
		event.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(event)

func _key(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	get_viewport().push_input(event)
	var release := event.duplicate() as InputEventKey
	release.pressed = false
	get_viewport().push_input(release)

func _expect(ok: bool, label: String) -> void:
	if ok:
		print("通过：", label)
		_passed += 1
	else:
		push_error("失败：" + label)
		_failed += 1
