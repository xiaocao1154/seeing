extends Node3D

# 1-3 序列锁集成测试：验证"顺序对了开门、顺序错了清零"。
#
# 运行：
#   Godot_v4.3-stable_win64_console.exe --headless --path <proj> res://tests/test_level13.tscn

var _pass := 0
var _fail := 0

func _ready() -> void:
	var level := Level13Builder.new()
	add_child(level)
	level.build()
	var sonar := SonarSystem.new()
	add_child(sonar)
	await get_tree().process_frame

	var gate := level.get_node_or_null("S3-01-GATE") as StaticBody3D
	var bar0 := level.get_node_or_null("S3-BAR-SHORT") as StaticBody3D
	var bar1 := level.get_node_or_null("S3-BAR-MID") as StaticBody3D
	var bar2 := level.get_node_or_null("S3-BAR-LONG") as StaticBody3D
	if gate == null or bar0 == null or bar1 == null or bar2 == null:
		print("  FAIL  关卡构件缺失")
		_fail += 1
		_finish()
		return

	# 错序：长 -> 短 -> 中，不该开门
	_knock(bar2)
	_knock(bar0)
	_knock(bar1)
	await get_tree().process_frame
	_check("错序不开门", gate.visible)

	# 正序：短 -> 中 -> 长
	_knock(bar0)
	_knock(bar1)
	_check("敲到第二根时门还关着", gate.visible)
	_knock(bar2)
	await get_tree().process_frame
	_check("正序开门", not gate.visible)

	_finish()

func _knock(body: StaticBody3D) -> void:
	TlaEvents.strike_hit.emit(body.global_position, Vector3.UP, body, false)

func _check(label: String, ok: bool) -> void:
	if ok:
		_pass += 1
		print("  PASS  %s" % label)
	else:
		_fail += 1
		print("  FAIL  %s" % label)

func _finish() -> void:
	print("[LEVEL13 TEST] passed=%d failed=%d" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)
