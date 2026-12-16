extends SceneTree

# 第一阶段配置自检：不依赖 autoload，直接读 .tres，避免 --script 模式全局名缺失。

var _passed: int = 0
var _failed: int = 0

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var visual := _load("res://resources/visual/default.tres") as TlaVisualConfig
	var perception := _load("res://resources/perception/default.tres") as TlaPerceptionConfig

	if visual == null:
		_fail("视觉资产加载失败")
	else:
		_approx("暗场底色 R", visual.clear_color.r, 0.011765, 0.001)
		# 0.03 是视觉重构时定的值：结构面必须压到近纯黑，逼玩家靠敲击感知。
		# 旧期望 0.12 属于水墨版，重敲 18m 同理——两条都是过期断言，不是回归。
		_approx("暗场可见度", visual.dark_visibility, 0.03)
		_approx("青蓝 R", visual.sonar_color.r, 0.290196, 0.001)
		_approx("出口金 R", visual.exit_gold.r, 0.784314, 0.001)
		_approx("波纹扩散时长", visual.ripple_expand_time, 1.2)

	if perception == null:
		_fail("感知资产加载失败")
	else:
		_approx("眼高", perception.eye_height, 1.65)
		_approx("波前速度", perception.wave_speed, 4.5)
		_approx("重敲半径", perception.heavy_radius, 7.0)
		_approx("轻敲半径", perception.tap_radius, 3.2)
		# 轻重分工的两个新参数（v1.0 设计）：指数衰减 + 近场过曝
		_approx("重敲衰减指数", perception.heavy_absorption_exponent, 0.7)
		_approx("近场盲区半径", perception.blind_radius, 2.2)
		_approx("回答波上限", perception.answer_max_heavy, 9.0)

	for id in [&"metal", &"wood", &"carpet", &"foam", &"water"]:
		var mat := _load("res://resources/materials/%s.tres" % id) as TlaMaterialAcoustic
		if mat == null:
			_fail("材质资产缺失：%s" % id)
		else:
			_check("材质字段已换方向：%s" % id, mat.edge_brightness >= 0.0 and mat.sonar_tint != Color.BLACK)

	# 数据资产未提供墨阶/宣纸色字段（换方向后作废）
	var src := FileAccess.get_file_as_string("res://scripts/resources/material_acoustic.gd")
	_check("材质资源无墨阶字段", not src.contains("ink_level"))
	_check("材质资源无宣纸色字段", not src.contains("paper_color"))

	print("[TLA TEST] passed=%d failed=%d" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)

func _load(path: String) -> Resource:
	if not ResourceLoader.exists(path):
		_fail("资产不存在：%s" % path)
		return null
	return ResourceLoader.load(path)

func _fail(label: String) -> void:
	_failed += 1
	print("  FAIL  %s" % label)

func _check(label: String, ok: bool) -> void:
	if ok:
		_passed += 1
		print("  PASS  %s" % label)
	else:
		_failed += 1
		print("  FAIL  %s" % label)

func _approx(label: String, actual: float, expected: float, eps: float = 0.0001) -> void:
	_check("%s = %.4f（期望 %.4f）" % [label, actual, expected], absf(actual - expected) <= eps)
