extends Node3D

# 1-2 谜题链集成测试：不靠手玩，直接把每一步的判定跑一遍。
#
# 验的是四件事：
#   1) 轻敲薄壁：什么都看不到（门不可见）
#   2) 重敲薄壁：门只给轮廓（有显影，但 ever_revealed 仍为 false）
#   3) 导声抵达：门完整显影，ever_revealed 变 true
#   4) 锁在导声之前敲不开、之后敲得开
#
# 运行：
#   Godot_v4.3-stable_win64_console.exe --headless --path <proj> res://tests/test_level12.tscn

var _pass := 0
var _fail := 0

func _ready() -> void:
	var level := Level12Builder.new()
	add_child(level)
	level.build()

	var sonar := SonarSystem.new()
	add_child(sonar)
	await get_tree().process_frame

	var gate := level.get_node_or_null("S2-01-GATE") as StaticBody3D
	var lock := level.get_node_or_null("P2-LOCK") as ResonanceLock
	var pipe_a := level.get_node_or_null("P2-PIPE-A") as ConductorPipe
	if gate == null or lock == null or pipe_a == null:
		_fail_msg("关卡构件缺失 gate=%s lock=%s pipeA=%s" % [gate, lock, pipe_a])
		_finish()
		return

	var gate_target := gate.get_node("RevealTarget") as RevealTarget

	# --- 1) 轻敲薄壁：门不该有任何显影 ---
	await _strike(Vector3(19.4, 0.06, 0.0), false, 1.0)
	_check("轻敲薄壁：门未显影", not gate_target.ever_revealed)

	# --- 2) 重敲薄壁：只给轮廓，不算"看见" ---
	await _strike(Vector3(19.4, 0.06, 0.0), true, 1.0)
	_check("重敲薄壁：仍不算完整显影（锁不该醒）", not gate_target.ever_revealed)

	# --- 3) 锁在导声之前敲不开 ---
	await _strike(Vector3(18.4, 0.06, 0.0), true, 0.3)
	_check("导声之前敲锁：门仍存在", gate.visible)

	# --- 4) 导声抵达：门完整显影 ---
	TlaEvents.conduction_finished.emit(pipe_a.world_end())
	await get_tree().create_timer(1.2).timeout
	_check("导声抵达：门完整显影", gate_target.ever_revealed)

	# --- 5) 现在敲锁能开 ---
	await _strike(Vector3(18.4, 0.06, 0.0), true, 0.3)
	_check("导声之后敲锁：门已打开", not gate.visible)

	_finish()

func _strike(point: Vector3, is_heavy: bool, wait: float) -> void:
	TlaEvents.strike_hit.emit(point, Vector3.UP, null, is_heavy)
	if wait > 0.0:
		await get_tree().create_timer(wait).timeout

func _check(label: String, ok: bool) -> void:
	if ok:
		_pass += 1
		print("  PASS  %s" % label)
	else:
		_fail += 1
		print("  FAIL  %s" % label)

func _fail_msg(msg: String) -> void:
	_fail += 1
	print("  FAIL  %s" % msg)

func _finish() -> void:
	print("[LEVEL12 TEST] passed=%d failed=%d" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)
