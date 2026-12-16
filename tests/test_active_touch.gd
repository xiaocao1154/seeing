extends Node3D

var _passed := 0
var _failed := 0
var _strikes: Array[bool] = []

func _ready() -> void:
	call_deferred("_test")

func _test() -> void:
	var previous_realism := TlaProgress.realism
	TlaProgress.realism = true
	var player := (load("res://scenes/player.tscn") as PackedScene).instantiate() as FirstPersonPlayer
	add_child(player)
	var market := Level32Builder.new()
	add_child(market)
	market.build()
	player.rotation.y = -PI * 0.5
	var obstacle := market.get_node("堆叠空筐") as StaticBody3D
	TlaEvents.strike_hit.connect(func(_p, _n, _o, heavy: bool) -> void: _strikes.append(heavy))
	_place_player(player, Vector3(16.05, 0.04, 1.2))
	await _frames(5)
	Input.action_press("sweep")
	var found := false
	for i in range(42):
		await get_tree().physics_frame
		if player.active_touch.contact_body == obstacle:
			found = true
			break
	_check(found and player.active_touch.cue_kind == &"obstacle", "市场空筐在撞上前可用 X 扫到")
	_check(player.global_position.x < obstacle.global_position.x - 1.2, "检测来自玩家前方杖尖")
	_check(_strikes.is_empty(), "X 接触不会发出轻敲或重敲的回声")
	_check(player.condition.stamina > 0.99, "扫探不额外消耗体力")
	Input.action_release("sweep")
	await _frames(3)
	_check(player.active_touch.contact_body == null and is_equal_approx(player.probe.scale.z, 1.0),
		"松开 X 后恢复盲杖姿势并结束接触")
	# 在市场嘈杂侧等待底噪升到实际区域的强度，再沿隔墙走。
	_place_player(player, Vector3(14.5, 0.04, -2.15))
	await _frames(82)
	var initial_x := player.global_position.x
	Input.action_press("trail")
	Input.action_press("move_up")
	Input.action_press("sprint")
	await _frames(32)
	_check(market.perception.noise >= 0.8 and player.active_touch.contact_body == market.get_node("摊区隔墙"),
		"市场高噪声处，侧手仍能保持墙面接触")
	var traveled := player.global_position.x - initial_x
	_check(traveled > 0.35 and traveled < 0.75, "扶墙时保留自主移动，Shift 不会突然加速")
	Input.action_release("move_up")
	Input.action_release("sprint")
	_place_player(player, Vector3(34.7, 0.04, -2.15))
	await _frames(5)
	_check(player.active_touch.contact_body == null, "走过墙端会自然失去接触")
	Input.action_release("trail")
	player.perform_strike(false)
	player.perform_strike(true)
	_check(_strikes == [false, true], "轻敲和重敲两种事件都保留")
	TlaProgress.realism = previous_realism
	print("主动触觉检查通过 %d 项，失败 %d 项" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _place_player(player: FirstPersonPlayer, at: Vector3) -> void:
	player.global_position = at
	player.velocity = Vector3.ZERO

func _frames(count: int) -> void:
	for i in range(count):
		await get_tree().physics_frame

func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
		print("通过：", message)
	else:
		_failed += 1
		push_error("失败：" + message)
