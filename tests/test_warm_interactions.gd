extends Node3D

const Community := preload("res://scripts/community/neighborhood_level.gd")
const Layout := preload("res://scripts/community/neighborhood_layout.gd")

var _level: NeighborhoodLevel
var _player: FirstPersonPlayer
var _heard := ""
var _pass := 0
var _fail := 0

func _ready() -> void:
	call_deferred("_run")

# 单点交互测试，位置按地图配置选取，不代替整条路线实走。
func _run() -> void:
	TlaEvents.story_line.connect(func(text: String, _seconds: float) -> void: _heard = text)
	if DisplayServer.get_name() != "headless":
		get_window().mode = Window.MODE_WINDOWED
		await get_tree().process_frame
		get_window().size = Vector2i(1280, 720)
	_player = preload("res://scenes/player.tscn").instantiate()
	add_child(_player)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var level := Level11Builder.new()
	add_child(level)
	level.build()
	var sonar := SonarSystem.new()
	add_child(sonar)
	_place(Vector3(0,0.1,0))
	_face(Vector2(5,0))
	await _frames(5)
	_key(KEY_E)
	_expect(_heard.is_empty(), "出生点按 E 不能隔空拉绳")
	_player.perform_strike(false)
	await _frames(17)
	await _shot("cane")
	_place(Vector3(15.7,0.12,0))
	_face(Vector2(20,0))
	await _frames(5)
	_key(KEY_E)
	_expect(level._bell_wait > 0.0 and _heard.contains("铃声"), "铃下按 E 触发")
	var messages := sonar._pending_pulses.size()
	_key(KEY_E)
	_expect(messages == 1 and sonar._pending_pulses.size() == 1, "不会连按刷声波")
	await _frames(67)
	var pillar := level.get_node("S1_01_Pillar_N/RevealTarget") as RevealTarget
	_expect(pillar.ever_revealed and pillar._lit.r > pillar._lit.b, "铃声照出暖色木柱")
	await _shot("bell")
	var tip := Vector3(16.8,0.04,0.24)
	_player.probe.pose_sweep(tip)
	_expect(_player.probe._tip.global_position.distance_to(tip) < 0.01 and _player.probe.scale.is_equal_approx(Vector3.ONE), "扫探杖头落点准确，手臂不伸缩")
	_player.probe.end_sweep()
	sonar.queue_free()
	level.queue_free()
	await _frames(3)
	_level = Community.new(17)
	add_child(_level)
	_level.build()
	_place(Vector3(33,0.08,68.55))
	await _at_point("market_outdoor_stall")
	_expect(_heard.contains("空筐") and _level._sound._knock_count == 2, "第一次问摊主不替玩家下单")
	_key(KEY_E)
	_expect(_level._sound._knock_count == 3 and _level.information().contains("三下"), "确认留菜，回想可查敲筐约定")
	_key(KEY_E)
	_expect(not _level._reserved and _level._sound._knock_count == 2, "取消留菜，恢复两击")
	_key(KEY_E)
	_key(KEY_E)
	_place(Vector3(20.9,0.07,85))
	await _frames(40)
	if DisplayServer.get_name() != "headless":
		_expect(_level._sound._crates.get_meta("orientation_hint").contains("三下") and _level._sound._knock_index > 0, "室内实际音源开始约定节奏")
	await _at_point("market_stall")
	_expect(_level._has_groceries and _player.bag_in_hand() and _level._sound._knock_count == 2, "取货只要按一次，摊位恢复正常节奏")
	var item := _level._checkout_item
	_key(KEY_E)
	_expect(item == _level._checkout_item, "不能重复取货")
	_place(Vector3(109,0.08,43.35))
	await _at_point("park_sign")
	_expect(_level._bench_sound_left > 0 and _heard.contains("长椅"), "公园牌可触发长椅位置声标")
	_level.queue_free()
	_player.set_shopping_bag(false)
	await _frames(3)
	_level = Community.new(15)
	add_child(_level)
	_level.build()
	_place(Vector3(33,0.08,68.55))
	await _at_point("market_outdoor_stall")
	_key(KEY_E)
	_place(Vector3(20.65,0.07,83.7))
	await _at_point("alternate_goods")
	_expect(_level._reserved and _level._wrong_goods, "留菜后仍能拿错干货")
	_place(Vector3(20.9,0.07,85))
	await _at_point("market_stall")
	_expect(_level._has_groceries and not _level._reserved and _level._sound._knock_count == 2, "拿干货换菜同样能完成预留并恢复两击")
	print("暖色互动通过 %d 项，失败 %d 项" % [_pass,_fail])
	get_tree().quit(0 if _fail == 0 else 1)

func _shot(id: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://.godot/heat_" + id + ".png")

func _at_point(id: String) -> void:
	_face(Layout.coord(_level.points[id]["position"]))
	await _frames(5)
	_key(KEY_E)

func _place(at: Vector3) -> void:
	_player.global_position = at
	_player.velocity = Vector3.ZERO

func _face(at: Vector2) -> void:
	var position := _player.global_position
	_player.rotation.y = atan2(position.x - at.x, position.z - at.y)

func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	get_window().push_input(event)
	var released := event.duplicate() as InputEventKey
	released.pressed = false
	get_window().push_input(released)

func _frames(count: int) -> void:
	for i in range(count):
		await get_tree().physics_frame

func _expect(ok: bool, what: String) -> void:
	if ok:
		_pass += 1
		print("通过 ", what)
	else:
		_fail += 1
		push_error("失败 " + what)
