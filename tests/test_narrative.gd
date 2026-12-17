extends Node

# 叙事合规测试 —— 不测功能，测"这还是一个普通盲人的故事吗"。
#
# 旧设定的词汇会随代码注释、残留字符串一路混进来，改一次文本不够，
# 必须有一个自动检查：任何一句**会被玩家看到的话**都不许再出现实验体/义体/器官改造语法。
#
# 只检查"会显示出来的行"（emit / notice_board / 牌子文本 / 记录条目），
# 不检查注释——注释里写"原来这里是 ASSCENSION"是允许的，玩家看不到。

const MESSAGES_PATH := "res://data/system_messages.json"

const SCAN_FILES: Array[String] = [
	"res://scripts/main.gd",
	"res://scripts/main_menu.gd",
	"res://scripts/hud/system_hud.gd",
	"res://scripts/story/cutscene_director.gd",
	"res://scripts/story/story_dead_end.gd",
	"res://scripts/story/story_blockade.gd",
	"res://scripts/story/story_blind_sidewalk.gd",
	"res://scripts/props/blocking_scooter.gd",
	"res://scripts/touch_plate.gd",
	"res://scripts/glass_door.gd",
	"res://scripts/resonance_lock.gd",
	"res://scripts/level_exit.gd",
	"res://scripts/sonar_system.gd",
	"res://scripts/level_2_3_builder.gd",
	"res://scripts/level_2_5_builder.gd",
	"res://scripts/hazards/crowd_walker.gd",
	"res://scripts/first_person_player.gd",
	"res://scripts/autoload/tla_notes.gd",
]

# 旧设定词 + 超能力/怜悯词。「看见」「眼睛」不列——它们是普通中文，
# 只在专门描写主角自身时才禁止，这里用更精确的组合词替代。
const BANNED: Array[String] = [
	"升格", "载体", "义体", "植入", "改造", "实验体", "编号", "七号",
	"协议", "通道离线", "偏差", "校准", "献祭", "器官",
	"睁开眼", "重见光明", "勇敢", "坚强", "了不起", "你能做到",
	"同情", "可怜", "不幸", "命运",
	"SENSORY INPUT", "ASCENSION", "VESSEL", "PROSTHESIS", "SIGNAL LOST",
	"SECTOR CLEARED", "RESONANCE LOCK", "CONDUCTION REACHED",
]

# 允许出现的、必须保留的词（防止有人"顺手"把关键句也删了）
const MUST_KEEP: Array[String] = [
	"你怎么不看路啊",
	"不要把电动车停在盲道上",
	"手撑到的地方是车轮",
	"我喊了",
]

var _passed: int = 0
var _failed: int = 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	_check_json_texts()
	_check_displayed_lines()
	_check_notes()
	_check_goals()
	_check_story_lines_kept()

	print("[NARRATIVE TEST] passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _check_json_texts() -> void:
	if not FileAccess.file_exists(MESSAGES_PATH):
		_fail("系统文字库不存在")
		return
	var raw := FileAccess.get_file_as_string(MESSAGES_PATH)
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		_fail("系统文字库无法解析")
		return
	var count := 0
	var root: Dictionary = parsed
	for key in root.keys():
		var group: Variant = root[key]
		if not group is Array:
			continue
		for item in group:
			if not (item is Dictionary):
				continue
			var entry: Dictionary = item
			if not entry.has("text"):
				continue
			count += 1
			var text := String(entry["text"])
			_check_banned(text, "system_messages:" + String(entry.get("id", "?")))
	if count != 36:
		_fail("系统文字条数应为 36，实际 %d" % count)
	else:
		_ok("系统文字 36 条，无旧设定词")

func _check_displayed_lines() -> void:
	var hits := 0
	for path in SCAN_FILES:
		if not FileAccess.file_exists(path):
			_fail("找不到文件：%s" % path)
			continue
		var text := FileAccess.get_file_as_string(path)
		for line in text.split("\n"):
			var l := String(line)
			if not (l.contains("emit(") or l.contains("notice_board(") \
					or l.contains("line.text =") or l.contains("line_in_notes(")):
				continue
			for word in BANNED:
				if l.contains(word):
					_fail("%s 里有旧设定词「%s」：%s" % [path.get_file(), word, l.strip_edges()])
					hits += 1
	if hits == 0:
		_ok("所有会显示的行无旧设定词（扫描 %d 个文件）" % SCAN_FILES.size())

func _check_notes() -> void:
	if TlaNotes.NOTES.size() != 13 or TlaNotes.LEVELS_FOR_NOTES != [1,2,3,4,5,6,7,8,9,10,17,19,20]:
		_fail("十条旧记录及三条社区记录的关卡对应有误，实际 %d 条" % TlaNotes.NOTES.size())
		return
	for n in TlaNotes.NOTES:
		var title := String(n["title"])
		var body := String(n["body"])
		var bad := false
		for word in BANNED:
			if title.contains(word) or body.contains(word):
				_fail("记录里有旧设定词「%s」：%s" % [word, title])
				bad = true
		if not bad:
			continue
		return
	_ok("「我的记录」13 条，无旧设定词")

func _check_goals() -> void:
	var script: GDScript = load("res://scripts/main.gd")
	var consts: Dictionary = script.get_script_constant_map()
	if not consts.has("GOALS"):
		_fail("main.gd 里找不到 GOALS 常量")
		return
	var goals: Dictionary = consts["GOALS"]
	var need: Array[int] = TlaProgress.playable_levels()
	for id in need:
		if not goals.has(id):
			_fail("关卡 %d 没有当前目标文案" % id)
			return
	_ok("%d 个可选关卡都有当前目标文案" % need.size())

	# 第三幕返程三句的数据形状：每项必须是 [文本, 秒数]。
	# 形状错了会在 2-5 通关那一刻才炸，那时没人看得到报错——所以在这里挡。
	if not consts.has("ENDING_LINES"):
		_fail("main.gd 里找不到 ENDING_LINES")
		return
	var ending: Array = consts["ENDING_LINES"]
	if ending.size() != 3:
		_fail("返程收尾应为 3 句，实际 %d" % ending.size())
		return
	for item in ending:
		if not (item is Array) or (item as Array).size() != 2:
			_fail("返程收尾每项应为 [文本, 秒数]：%s" % str(item))
			return
		if String((item as Array)[0]).is_empty():
			_fail("返程收尾有空的文本")
			return
	_ok("第三幕返程 3 句，数据形状正确")

func _check_story_lines_kept() -> void:
	var all := ""
	for path in SCAN_FILES:
		if FileAccess.file_exists(path):
			all += FileAccess.get_file_as_string(path)
	for line in MUST_KEEP:
		if all.contains(line):
			_ok("保留关键句：" + line)
		else:
			_fail("关键句被删掉了：" + line)

func _check_banned(text: String, where: String) -> void:
	for word in BANNED:
		if text.contains(word):
			_fail("%s 含旧设定词「%s」：%s" % [where, word, text])
			return

func _ok(msg: String) -> void:
	_passed += 1
	print("  PASS  " + msg)

func _fail(msg: String) -> void:
	_failed += 1
	print("  FAIL  " + msg)
