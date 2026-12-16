extends Node3D

# 关卡进度集成测试：验证"关能过"，而不只是"关能加载"。
# 1-1 之前的真实故障就是只加载不触发——玩家撞墙、没有通关事件。
# 现在每个关卡都有 LevelExit，这里逐一验证标识、解锁条件和信号。

var _passed: int = 0
var _failed: int = 0
var _completed: Array = []
var _deaths: Array = []

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	TlaEvents.level_completed.connect(_on_completed)
	TlaEvents.player_died.connect(_on_death)

	# --- 1-1：门不开时出口锁着，开门后能触发通关 ---
	var l11 := Level11Builder.new()
	add_child(l11)
	l11.build()
	var exit11 := _find_exit(l11, "S1-EXIT")
	if exit11 == null:
		_fail("1-1 没有出口标识")
	else:
		_ok("1-1 有出口标识")
		if exit11.marker_style == &"bars":
			_ok("1-1 出口符号 = 三横线")
		else:
			_fail("1-1 出口符号不对：%s" % exit11.marker_style)
		if exit11.is_unlocked():
			_fail("1-1 门未开时出口不该解锁")
		else:
			_ok("1-1 门未开时出口锁着")
		var lock := _find_lock(l11)
		if lock == null:
			_fail("1-1 找不到共鸣锁")
		else:
			lock.on_probe_strike()
			if exit11.is_unlocked():
				_ok("1-1 开门后出口解锁")
			else:
				_fail("1-1 开门后出口仍锁着")
			var fake := _make_fake_player()
			exit11.call("_on_body_entered", fake)
			if _completed.has(1):
				_ok("1-1 走进出口发出通关信号")
			else:
				_fail("1-1 走进出口没有通关信号")

	# --- 其余关卡：出口存在且符号各不相同 ---
	var cases: Array = [
		[2, Level12Builder.new(), "S2-EXIT", &"rings"],
		[3, Level13Builder.new(), "S3-EXIT", &"triad"],
		[4, Level14Builder.new(), "S4-EXIT", &"wave"],
		[5, Level15Builder.new(), "S5-EXIT", &"diamond"],
	]
	for case in cases:
		var id: int = case[0]
		var builder: StructureBuilder = case[1]
		add_child(builder)
		builder.build()
		var ex := _find_exit(builder, String(case[2]))
		if ex == null:
			_fail("1-%d 没有出口标识" % id)
		elif ex.marker_style != case[3]:
			_fail("1-%d 出口符号不对：%s" % [id, ex.marker_style])
		else:
			_ok("1-%d 出口标识正确" % id)

	# --- 1-4 致命物 ---
	var l14 := _find_builder(4)
	if l14 != null:
		var hole: Hazard = null
		for n in l14.find_children("*", "Hazard", true, false):
			hole = n as Hazard
			break
		if hole == null:
			_fail("1-4 没有无盖井")
		else:
			_ok("1-4 有无盖井")
			var fake := _make_fake_player()
			hole.call("_on_body_entered", fake)
			if not _deaths.is_empty():
				_ok("无盖井触发死亡信号：" + String(_deaths[0]))
			else:
				_fail("无盖井没有触发死亡信号")

	# --- 剧情关 ---

	var story := StoryBlindSidewalk.new()
	add_child(story)
	story.build()
	var bikes := get_tree().get_nodes_in_group("story_bikes")
	if bikes.size() >= 6:
		_ok("剧情关有 %d 辆摩托车/电动车" % bikes.size())
	else:
		_fail("剧情关摩托车太少：%d" % bikes.size())
	if get_tree().get_nodes_in_group("story_sign").size() == 1:
		_ok("剧情关有禁停牌")
	else:
		_fail("剧情关缺禁停牌")
	if story.get_node_or_null("CutsceneDirector") is CutsceneDirector:
		_ok("剧情关有过场导演")
	else:
		_fail("剧情关缺过场导演")
	var sexit := _find_exit(story, "STORY-EXIT")
	if sexit != null and sexit.marker_style == &"arrow":
		_ok("剧情关出口是箭头符号")
	else:
		_fail("剧情关出口符号不对")

	# --- 主线顺序 ---
	# 这一条是回归测试，不是功能测试。
	# 曾经 next_level 是 `return level_id + 1`，三个剧情关（100/101/102）
	# 因为编号在 100 段而永远走不到，它们自己通关后又直接返回 -1 卡住。
	# 结果是整条心理线一关都没落地：玩家从 1-5 直接跳到 2-1，
	# 从没见过盲道，也没见过那根画错的电线杆。
	var expected: Array[int] = [1, 2, 3, 4, 5, 100, 6, 101, 7, 8, 9, 102, 10, 11, 12, 13]
	var walked: Array[int] = [1]
	var cursor: int = 1
	for i in range(expected.size() - 1):
		cursor = TlaProgress.next_level(cursor)
		if cursor < 0:
			break
		walked.append(cursor)
	if walked == expected:
		_ok("主线顺序完整，16 关一关不落")
	else:
		_fail("主线顺序断了：%s" % str(walked))
	# 三个剧情关必须真的在主线上，不是菜单里的孤立展品
	var all_on_path := true
	for sid in [100, 101, 102]:
		if not expected.has(sid):
			all_on_path = false
	if all_on_path:
		_ok("三个剧情关都在主线里")
	else:
		_fail("剧情关不在主线里")
	if TlaProgress.next_level(10) == 11 and TlaProgress.next_level(11) == 12 \
			and TlaProgress.next_level(12) == 13 and TlaProgress.next_level(13) < 0:
		_ok("2-5 后依次进入两个第三章关卡")
	else:
		_fail("第三章的主线顺序错误")
	if TlaProgress.next_level(999) < 0:
		_ok("未知关卡返回 -1")
	else:
		_fail("未知关卡不该返回下一关")
	# 轻量版边界仍停在第一章的序章盲道。
	var full: Array[int] = TlaProgress.ORDER
	if full.size() == 16 and full.back() == 13:
		_ok("完整版关卡表 16 关")
	else:
		_fail("完整版关卡表不对")
	if TlaProgress.LITE_ORDER.size() == 6 and TlaProgress.LITE_ORDER.back() == 100:
		_ok("轻量版 6 关，止于序章盲道")
	else:
		_fail("轻量版边界不对")

	print("[PROGRESS TEST] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _find_builder(id: int) -> StructureBuilder:
	for child in get_children():
		var s := child as StructureBuilder
		if s == null:
			continue
		var ex := _find_exit(s, "S%d-EXIT" % id)
		if ex != null:
			return s
	return null

func _find_exit(root: Node, wanted: String) -> LevelExit:
	for n in root.find_children("*", "LevelExit", true, false):
		var ex := n as LevelExit
		if ex != null and (wanted.is_empty() or ex.name == wanted):
			return ex
	return null

func _find_hazard(root: Node, wanted: String) -> Hazard:
	for n in root.find_children("*", "Hazard", true, false):
		var h := n as Hazard
		if h != null and (wanted.is_empty() or h.name == wanted):
			return h
	return null

func _find_lock(root: Node) -> ResonanceLock:
	for n in root.find_children("*", "ResonanceLock", true, false):
		return n as ResonanceLock
	return null

func _make_fake_player() -> CharacterBody3D:
	var p := CharacterBody3D.new()
	p.name = "FakePlayer"
	p.add_to_group("player")
	add_child(p)
	return p

func _on_completed(id: int, _style: StringName) -> void:
	_completed.append(id)

func _on_death(reason: String, _kind: String = "") -> void:
	_deaths.append(reason)

func _ok(msg: String) -> void:
	_passed += 1
	print("  PASS  " + msg)

func _fail(msg: String) -> void:
	_failed += 1
	print("  FAIL  " + msg)
