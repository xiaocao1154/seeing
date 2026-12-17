extends Node

# 「我的记录」——主角自己会记下来的东西。
#
# 两条来源，刻意分开：
#   1) 笔记（10 条）：按关卡解锁。001 在 1-1 解锁，010 在 2-5 解锁。
#      它们是主角已经知道的事，不是机构文件；没有"接收通告"，没有"载体变更"。
#   2) 环境记录：由**实际行为**产生——摸读一块牌子、第一次踩上某种地面、
#      撞到某类东西。玩家做过什么，这里才有什么。没做过就是空的。
#
# 存 user://tla_notes.cfg，跨会话保留：这一份"我认得了"的记忆，和存档是一回事。

const SAVE_PATH := "user://tla_notes.cfg"

# 索引 = 解锁它的关卡 ID。第 0 条给 1-1，依次到 2-5。
const NOTES: Array[Dictionary] = [
	{"title": "001  门禁卡 / DOOR CARD", "body": "背面有凸点。三下短，两下长。是楼号。"},
	{"title": "002  电梯告示 / NOTICE ON THE LIFT", "body": "9 月到 12 月停运检修。贴得比门框高一点。"},
	{"title": "003  楼道灯是坏的 / THE STAIRWELL LIGHT", "body": "四楼那盏不亮，一直没人换。亮不亮对我不影响。"},
	{"title": "004  敲管子的约定 / TWO SHORT, ONE LONG", "body": "七楼老太太。两短是她在，一长是我到楼下了。"},
	{"title": "005  三级台阶 / THE THIRD STEP", "body": "后院那道门，第三级是松的。抬脚高一点。"},
	{"title": "006  玻璃门往左推 / PULL LEFT", "body": "商场那扇。把手在右侧，但门是往左开的。"},
	{"title": "007  过街的声音 / CROSSING", "body": "这个路口没有提示音。听车流断开的空档。"},
	{"title": "008  站台第二根柱子 / SECOND COLUMN", "body": "柱子中段有块凸起来的广告钉。摸到它就离出口不远。"},
	{"title": "009  一块门牌 / A DOORPLATE", "body": "五家店的门牌都在门柱上，高度刚好。得用手读。"},
	{"title": "010  回来的路 / THE WAY BACK", "body": "回去比来的时候快。不是因为路短了。"},
	{"title": "011  晚饭", "body": "我买菜，她洗碗。姐姐说星期天去楼下吃长桌饭，谁也不用洗。"},
	{"title": "012  东口的扶栏", "body": "饭盒还给老周了。那条巷子里的凸条一直铺到了头。"},
	{"title": "013  留个座", "body": "一张桌子一个结，一张两个。下回布置长桌饭，我也去帮着系。"},
]

const LEVELS_FOR_NOTES: Array[int] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 17, 19, 20]

var unlocked: Array[int] = []
var found: Array[String] = []

func _ready() -> void:
	_load()

# 通关一关 → 解锁对应那条笔记。无法对应的关卡（特色关）不解锁。
func unlock_for_level(level_id: int) -> void:
	var idx := LEVELS_FOR_NOTES.find(level_id)
	if idx < 0:
		return
	unlock(idx)

func unlock(index: int) -> void:
	if index < 0 or index >= NOTES.size():
		return
	if unlocked.has(index):
		return
	unlocked.append(index)
	TlaEvents.note_added.emit(String(NOTES[index]["title"]))
	_save()

func is_unlocked(index: int) -> bool:
	return unlocked.has(index)

# 环境记录：同一句只记一次，避免走两遍就刷屏。
func remember(text: String) -> void:
	var t := text.strip_edges()
	if t.is_empty() or found.has(t):
		return
	found.append(t)
	TlaEvents.note_added.emit(t)
	_save()

func count_text() -> String:
	return "%d / %d" % [found.size(), NOTES.size()]

func _save() -> void:
	if TlaDeveloper.sandboxed():
		return
	var cfg := ConfigFile.new()
	cfg.set_value("notes", "unlocked", unlocked)
	cfg.set_value("notes", "found", found)
	cfg.save(SAVE_PATH)

func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	var u: Variant = cfg.get_value("notes", "unlocked", [])
	if u is Array:
		for v in u:
			unlocked.append(int(v))
	var f: Variant = cfg.get_value("notes", "found", [])
	if f is Array:
		for v in f:
			found.append(String(v))
