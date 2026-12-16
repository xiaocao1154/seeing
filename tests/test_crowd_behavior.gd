extends Node3D

# NPC 行为回归。
#
# 这几条都是"设计文档里写了、代码里其实没成立"的行为：
#   · 被行人撞开半米 —— 实际位移只有十几厘米；
#   · 陪同的人等你时会突然没声音；
#   · 过街按住按钮后，有声车被压到几乎听不见；
#   · 敲旁边的墙也能把挡路车的车主叫出来；
#   · 行人路线一旦被几何挡住，会直接穿过去。
# 写成断言，防止修好之后再退回去。

var _passed := 0
var _failed := 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	await _test_shove_moves_player()
	await _test_walker_pushes_player()
	await _test_walker_stops_at_wall()
	await _test_scooter_ignores_other_collider()
	_test_vehicle_hold_stays_audible()
	print("NPC 行为检查通过 %d 项，失败 %d 项" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _floor() -> void:
	var body := StaticBody3D.new()
	body.name = "TestFloor"
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 0.2, 60.0)
	cs.shape = box
	body.add_child(cs)
	body.position = Vector3(0.0, -0.1, 0.0)
	add_child(body)

func _spawn_player(at: Vector3) -> FirstPersonPlayer:
	var player := (load("res://scenes/player.tscn") as PackedScene).instantiate() as FirstPersonPlayer
	add_child(player)
	player.global_position = at
	player.velocity = Vector3.ZERO
	return player

func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame

func _seconds(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await get_tree().physics_frame
		left -= get_physics_process_delta_time()

func _test_shove_moves_player() -> void:
	_floor()
	var player := _spawn_player(Vector3(0.0, 0.1, 0.0))
	await _frames(8)
	var before := player.global_position
	player.apply_shove(Vector3(2.2, 0.0, 0.0))
	await _seconds(1.2)
	var moved := Vector2(player.global_position.x - before.x, player.global_position.z - before.z).length()
	_expect(moved >= 0.30 and moved <= 0.95, "推搡真的把人推开（%.2f 米，设计值约半米）" % moved)
	player.queue_free()
	await _frames(2)

func _test_walker_pushes_player() -> void:
	var player := _spawn_player(Vector3(0.0, 0.1, 0.0))
	await _frames(8)
	var walker := CrowdWalker.new()
	walker.setup(Vector3(-2.0, 0.0, 0.0), Vector3(2.0, 0.0, 0.0), 1.3, 0.0)
	walker.push_strength = 2.2
	add_child(walker)
	var before := player.global_position
	await _seconds(3.0)
	var moved := Vector2(player.global_position.x - before.x, player.global_position.z - before.z).length()
	_expect(moved >= 0.25, "行人撞上来会把人推开（%.2f 米）" % moved)
	walker.queue_free()
	player.queue_free()
	await _frames(2)

func _test_walker_stops_at_wall() -> void:
	var wall := StaticBody3D.new()
	wall.name = "TestWall"
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.3, 3.0, 6.0)
	cs.shape = box
	wall.add_child(cs)
	wall.position = Vector3(1.0, 1.5, 0.0)
	add_child(wall)
	var walker := CrowdWalker.new()
	walker.setup(Vector3(-2.0, 0.0, 0.0), Vector3(2.0, 0.0, 0.0), 1.3, 0.0)
	walker.push_strength = 0.0
	add_child(walker)
	var max_x := -INF
	for i in 240:
		await get_tree().physics_frame
		max_x = maxf(max_x, walker.global_position.x)
	# 墙体迎面在 x=0.85，行人半宽 0.275：不允许越过墙面。
	_expect(max_x <= 0.86, "行人被墙挡住，没有穿墙（最远 x=%.2f）" % max_x)
	walker.queue_free()
	wall.queue_free()
	await _frames(2)

func _test_scooter_ignores_other_collider() -> void:
	var scooter := BlockingScooter.new()
	add_child(scooter)
	scooter.global_position = Vector3(3.0, 0.0, 0.0)
	await _frames(2)
	var other := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.4, 1.0, 0.4)
	cs.shape = box
	other.add_child(cs)
	add_child(other)
	other.global_position = Vector3(4.6, 0.5, 0.0)
	await _frames(2)
	TlaEvents.strike_hit.emit(scooter.global_position + Vector3(1.4, 0.3, 0.0), Vector3.UP, other, false)
	await _frames(3)
	_expect(not scooter._triggered, "敲到旁边的墙不会把车主叫出来")
	TlaEvents.strike_hit.emit(scooter.global_position + Vector3(0.3, 0.4, 0.0), Vector3.UP, scooter, false)
	await _frames(3)
	_expect(scooter._triggered, "敲到车本身才会叫车主")
	other.queue_free()
	await _frames(2)

func _test_vehicle_hold_stays_audible() -> void:
	_expect(SilentVehicle.HOLD_VOLUME_DB >= -12.0,
		"过街停让时有声车仍听得见（%.0f dB）" % SilentVehicle.HOLD_VOLUME_DB)
	_expect(SilentVehicle.HOLD_PITCH_SCALE >= 0.75,
		"停让时只降音高不闷掉（%.2f）" % SilentVehicle.HOLD_PITCH_SCALE)

func _expect(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		push_error("FAIL " + label)
		print("  FAIL  ", label)
