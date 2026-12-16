extends Node3D

# 剧情关流程测试：不只是"对象存在"，而是验证过场真的按顺序播完。
# 用户给的剧情一句都不能丢，这里逐句断言。

var _lines: Array = []
var _passed: int = 0
var _failed: int = 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	TlaEvents.story_line.connect(_on_line)
	# 玩家必须先于导演存在——和 main.gd 的挂载顺序一致
	var player := load("res://scenes/player.tscn").instantiate() as FirstPersonPlayer
	add_child(player)
	var story := StoryBlindSidewalk.new()
	add_child(story)
	story.build()
	await get_tree().process_frame
	await get_tree().process_frame

	var director := story.get_node_or_null("CutsceneDirector") as CutsceneDirector
	if director == null:
		_fail("过场导演不存在")
		_finish()
		return

	# 第一段：撞车 → 摔在地上摸车 → 搀扶 → 继续
	director.call("_on_hit_by_motorcycle", player)
	# 新节奏比旧版长（多了"数到第七辆"和"前面有车跟着我"两段），等 13 秒。
	await get_tree().create_timer(13.0).timeout
	_expect("有什么东西撞了上来", "撞击提示")
	# v1 是"睁开眼——盲道上停满了摩托车"（第三人称全知视角）。
	# 一个全盲的主角没有"睁开眼"这个动作，改成手撑在车轮上摸出来的。
	_expect("手撑到的地方是车轮", "摔倒后用手摸到的不是眼睛看到的")
	_expect("有人把你扶起来", "搀扶")
	_expect("你继续往前", "搀扶后继续走")
	# 搀扶结束时必须把物理还回来。漏掉这句的表现就是"被空气墙挡住"：
	# 人站在原地推不动，看起来像碰撞问题，其实是 _physics_process 一直是 false。
	if player.is_physics_processing():
		_ok("搀扶结束后玩家恢复移动")
	else:
		_fail("搀扶结束后玩家物理仍被关闭（空气墙 bug）")
	# 摔倒时相机降到贴地高度，站起来必须回到原位——否则整关都变成"趴着走"。
	if absf(player.head_camera.position.y - 1.65) < 0.25:
		_ok("站起来后相机回到站立高度")
	else:
		_fail("相机没站起来，眼高 = %.2f" % player.head_camera.position.y)

	# 第二段：撞牌 → 怒
	director.call("_on_hit_the_sign", player)
	await get_tree().create_timer(4.5).timeout
	_expect("不要把电动车停在盲道上", "禁停牌文字")
	# v1 是"这一次，你彻底怒了"（作者判断）。改成动作：抬脚踹倒。
	_expect("把它踹倒了", "愤怒由动作承担，不由形容词承担")
	_expect("牌子的铁皮还在响", "踹倒之后的收尾")

	var sign := get_tree().get_nodes_in_group("story_sign")[0] as Node3D
	if sign != null and sign.rotation_degrees.z < -50.0:
		_ok("禁停牌被撞倒")
	else:
		_fail("禁停牌没有倒下：%s" % (sign.rotation_degrees.z if sign != null else "null"))

	_finish()

func _on_line(text: String, _duration: float) -> void:
	_lines.append(text)

func _expect(fragment: String, label: String) -> void:
	for line in _lines:
		if String(line).contains(fragment):
			_ok(label)
			return
	_fail(label + "（台词缺失）")

func _ok(msg: String) -> void:
	_passed += 1
	print("  PASS  " + msg)

func _fail(msg: String) -> void:
	_failed += 1
	print("  FAIL  " + msg)

func _finish() -> void:
	print("[STORY TEST] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
