extends Node

# 关卡进度。主菜单选关、通关记录都用这一份，存到 user://tla_progress.cfg。
# 不加 class_name：autoload 名已经是 TlaProgress，重复声明会和全局类名撞。

const SAVE_PATH := "user://tla_progress.cfg"
const STORY_LEVEL: int = 100
const NEIGHBORHOOD_LEVEL := 14
const COMMUNITY_LEVELS: Array[int] = [14, 15, 16, 17, 18, 19, 20]
const PRACTICE_LEVELS: Array[int] = [21, 22]
const WEEKEND: Array[int] = [17, 18, 19, 20]
const MIX_KEYS := ["master", "music", "ambience", "cues"]
signal comfort_changed

enum CameraMotion { OFF, LOW, MEDIUM, HIGH }
const CAMERA_MOTION_LABELS: Array[String] = ["关闭", "低", "中", "高"]
const CAMERA_MOTION_SCALES: Array[float] = [0.0, 0.38, 0.68, 1.0]

# 主线的真实顺序。
#
# 这里曾经是 `return level_id + 1` —— 一个看起来无害、实际上把整条故事线
# 拆散的实现：三个剧情关（100 盲道 / 101 断头 / 102 围堵）的编号在 100 段，
# 纯数字递增永远走不到它们，而且它们自己通关后又因为 `level_id >= STORY_LEVEL`
# 直接返回 -1，卡在原地。
#
# 后果是：玩家从 1-5 出来直接跳到 2-1，从没走过盲道；玩到 2-1 直接跳到 2-2，
# 从没见过那根画错的电线杆。整条"依赖 → 被背叛 → 转向人"的心理线
# 一关都没落地，剧情关只能从菜单里单独点进去，成了三个孤立的展品。
#
# 现在用显式顺序表：加关卡就是往这里插一项，不用再猜编号规律。
const ORDER: Array[int] = [
	1, 2, 3, 4, 5,        # 第一幕 · 下楼
	100,                  # ◇ 盲道
	6,                    # 2-1 盲道上的车
	101,                  # ◇ 断头
	7, 8, 9,              # 2-2 静音 / 2-3 玻璃门 / 2-4 站台
	102,                  # ◇ 围堵
	10,                   # 2-5 门牌
	11, 12, 13,           # 第三章 · 恢复生活
]

# 在线轻量版的边界。
#
# 网页首屏要下载 39MB wasm + 21MB pck，再塞进 13 关的剧情、音频、道具，
# 对一个"先看看这是什么"的访客太重。所以线上只放到第一幕五关 + 序章盲道：
# 足够看懂"敲→波→显影"和"盲道是坏的"这两件事，剩下的留给离线完整版。
# 用 custom feature "lite" 控制，同一套源码，不改逻辑就是改内容边界。
const LITE_ORDER: Array[int] = [1, 2, 3, 4, 5, 100]
const LITE_LAST: int = 100

static func is_lite() -> bool:
	return OS.has_feature("lite")

static func active_order() -> Array[int]:
	return LITE_ORDER if is_lite() else ORDER

static func playable_levels() -> Array[int]:
	var levels := active_order().duplicate()
	if not is_lite():
		levels.append_array(COMMUNITY_LEVELS)
		levels.append_array(PRACTICE_LEVELS)
	return levels

var selected_level: int = 1
var resume_level: int = 0
var street_seed: int = 0
var meal_seat := 0
var weekend := false
var _market_care: Dictionary = {}
var larger_text := false
var look_scale := 1.0
var mix := {"master": 1.0, "music": 1.0, "ambience": 1.0, "cues": 1.0}
var menu_motion: bool = true
var menu_volume := 0.85
var menu_weather := 0
var menu_pixel := true
var menu_track := 0
var menu_paused := false
var menu_contrast := false
var camera_motion: int = CameraMotion.LOW:
	set(value):
		camera_motion = clampi(value, CameraMotion.OFF, CameraMotion.HIGH)
var stable_camera: bool:
	get:
		return camera_motion == CameraMotion.OFF
	set(value):
		if value != (camera_motion == CameraMotion.OFF):
			camera_motion = CameraMotion.OFF if value else CameraMotion.LOW
var center_dot: bool = true
var camera_fov: float = 75.0
var completed: Array[int] = []
var story_completed: bool = false
# 真实模式：跑、绊倒、撞疼、肢体受伤。默认关闭——
# 展台上第一次玩的人不该被一堵墙教育，先让他看懂这个世界。
var realism: bool = false

func _ready() -> void:
	_load()
	_apply_comfort()

func _apply_comfort() -> void:
	TlaConfig.perception.mouse_sensitivity = 0.0032 * look_scale
	AudioBus.set_levels(mix.master, mix.music, mix.ambience, mix.cues)

func set_comfort(key: String, value: float) -> void:
	if key == "look":
		look_scale = clampf(value, 0.5, 3.0)
	elif key in MIX_KEYS:
		mix[key] = clampf(value, 0.0, 1.0)
	else:
		return
	_apply_comfort()
	_save()

func toggle_larger_text() -> void:
	larger_text = not larger_text
	_save()
	comfort_changed.emit()

func level_title(id: int) -> String:
	const TITLES := {
		1: "1-1  金属与吸音", 2: "1-2  薄壁", 3: "1-3  应答", 4: "1-4  湿回廊", 5: "1-5  静默区",
		100: "◇  盲道", 6: "2-1  盲道上的车", 101: "◇  断头", 7: "2-2  静音", 8: "2-3  玻璃门",
		9: "2-4  站台", 102: "◇  围堵", 10: "2-5  门牌",
		11: "3-1  来不及了", 12: "3-2  喧嚣之中", 13: "3-3  顺路还饭盒", 14: "普通日 · 平凡的一天",
		15: "赶集日 · 今晚做汤", 16: "施工日 · 换一条路", 17: "忙碌的星期六",
		18: "同一条路 · 修整前", 19: "同一条路 · 修整后", 20: "星期天 · 留个座",
		21: "练习 · 晒衣架下", 22: "练习 · 两只布袋",
	}
	return TITLES.get(id, "关卡 %d" % id)

func is_completed(level_id: int) -> bool:
	return completed.has(level_id)

func mark_completed(level_id: int) -> void:
	# 100 以上都算特色剧情关。原来只判 ==100，加了「断头」之后那样写会漏记。
	if level_id >= STORY_LEVEL:
		story_completed = true
	if not completed.has(level_id):
		completed.append(level_id)
	_save()

func select(level_id: int) -> void:
	selected_level = level_id
	_save()

func enter_level(level_id: int, fresh_layout: bool = false, weekend_start: bool = false) -> void:
	# 短练习记录通关，但不占用周末连玩或其他章节的续玩位置。
	if level_id in PRACTICE_LEVELS and resume_level > 0 and resume_level not in PRACTICE_LEVELS:
		return
	if not playable_levels().has(level_id):
		return
	if fresh_layout and level_id in [15, 17]:
		_market_care.erase(level_id)
	if fresh_layout or level_id not in WEEKEND:
		weekend = weekend_start and level_id == WEEKEND[0]
	var new_layout := level_id == 10 and (fresh_layout or resume_level != 10 or street_seed == 0)
	if new_layout:
		street_seed = maxi(1, randi())
	# 重新挑这一天时才更换座位。暂停重开或继续游戏保留已经摸过的布局。
	if level_id == 20 and fresh_layout and is_completed(20):
		meal_seat = 1 - meal_seat
	if resume_level != level_id or fresh_layout or new_layout:
		resume_level = level_id
		_save()

func finish_route() -> void:
	weekend = false
	resume_level = 0
	_save()

# 记录这一趟的游戏内支出，以较严重的一次为准，不按碰撞或重开次数叠加。
func record_market_care(level_id: int, outcome: StringName, fee: int) -> bool:
	if not level_id in [15, 17]:
		return false
	var cost := clampi(fee, 0, 100)
	var previous := market_care(level_id)
	if not previous.is_empty() and cost <= int(previous.get("fee", 0)):
		return false
	_market_care[level_id] = {"outcome": outcome, "fee": cost}
	_save()
	return true

func market_care(level_id: int) -> Dictionary:
	var record: Variant = _market_care.get(level_id, {})
	return (record as Dictionary).duplicate() if record is Dictionary else {}

func next_community(level_id: int) -> int:
	# 「同一条路」单独开局时也保留原本的前后对照。
	if level_id == 18:
		return 19
	var index := WEEKEND.find(level_id)
	if weekend and index >= 0 and index + 1 < WEEKEND.size():
		return WEEKEND[index + 1]
	return -1

func set_menu_options(volume:float, weather:int, pixel:bool, contrast:bool) -> void:
	menu_volume = clampf(volume, 0.0, 1.0)
	menu_weather = clampi(weather, 0, 2)
	menu_pixel = pixel
	menu_contrast = contrast
	_save()

func set_radio(track:int, paused:bool) -> void:
	menu_track = clampi(track,0,1)
	menu_paused = paused
	_save()

func set_menu_motion(enabled: bool) -> void:
	menu_motion = enabled
	_save()

func set_camera_preferences(stable: bool, center: bool, field_of_view: float) -> void:
	stable_camera = stable
	center_dot = center
	camera_fov = clampf(field_of_view, 60.0, 95.0)
	_save()

func set_camera_motion(value: int) -> void:
	camera_motion = value
	_save()

func camera_motion_scale() -> float:
	return CAMERA_MOTION_SCALES[camera_motion]

func camera_motion_label() -> String:
	return CAMERA_MOTION_LABELS[camera_motion]

func set_realism(on: bool) -> void:
	realism = on
	_save()

# 主线下一关。返回 -1 表示这条路走完了。
# 剧情关也在主线上——它们不是支线展品，是路上的三段。
func next_level(level_id: int) -> int:
	var order := active_order()
	var i: int = order.find(level_id)
	if i < 0 or i + 1 >= order.size():
		return -1
	return order[i + 1]

func _save() -> void:
	if TlaDeveloper.sandboxed():
		return
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "selected", selected_level)
	cfg.set_value("progress", "completed", completed)
	cfg.set_value("progress", "story_completed", story_completed)
	cfg.set_value("progress", "realism", realism)
	cfg.set_value("progress", "resume_level", resume_level)
	cfg.set_value("progress", "street_seed", street_seed)
	cfg.set_value("progress", "meal_seat", meal_seat)
	cfg.set_value("progress", "weekend", weekend)
	cfg.set_value("progress", "market_care", _market_care)
	cfg.set_value("settings", "larger_text", larger_text)
	cfg.set_value("settings", "look_scale", look_scale)
	for key in MIX_KEYS:
		cfg.set_value("settings", key, mix[key])
	cfg.set_value("settings", "menu_track", menu_track)
	cfg.set_value("settings", "menu_paused", menu_paused)
	cfg.set_value("settings", "menu_motion", menu_motion)
	cfg.set_value("settings", "menu_volume", menu_volume)
	cfg.set_value("settings", "menu_weather", menu_weather)
	cfg.set_value("settings", "menu_pixel", menu_pixel)
	cfg.set_value("settings", "menu_contrast", menu_contrast)
	cfg.set_value("settings", "stable_camera", stable_camera)
	cfg.set_value("settings", "camera_motion", camera_motion)
	cfg.set_value("settings", "center_dot", center_dot)
	cfg.set_value("settings", "camera_fov", camera_fov)
	var temp := SAVE_PATH + ".tmp"
	var directory := DirAccess.open("user://")
	if cfg.save(temp) != OK or directory.rename(temp, SAVE_PATH) != OK:
		push_error("进度写入失败，请检查存档目录和磁盘空间。")

func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	selected_level = int(cfg.get_value("progress", "selected", 1))
	completed.clear()
	var history: Variant = cfg.get_value("progress", "completed", [])
	if history is Array:
		for id in history:
			if id is int and not completed.has(id):
				completed.append(id)
	story_completed = bool(cfg.get_value("progress", "story_completed", false))
	realism = bool(cfg.get_value("progress", "realism", false))
	var legacy_resume := selected_level if selected_level != 1 or not completed.is_empty() else 0
	resume_level = int(cfg.get_value("progress", "resume_level", legacy_resume))
	street_seed = int(cfg.get_value("progress", "street_seed", 0))
	meal_seat = clampi(int(cfg.get_value("progress", "meal_seat", 0)), 0, 1)
	weekend = resume_level in WEEKEND and bool(cfg.get_value("progress", "weekend", false))
	var saved_care: Variant = cfg.get_value("progress", "market_care", {})
	_market_care = saved_care if saved_care is Dictionary else {}
	larger_text = bool(cfg.get_value("settings", "larger_text", false))
	look_scale = clampf(float(cfg.get_value("settings", "look_scale", 1.0)), 0.5, 3.0)
	for key in MIX_KEYS:
		mix[key] = clampf(float(cfg.get_value("settings", key, 1.0)), 0.0, 1.0)
	menu_track = clampi(int(cfg.get_value("settings","menu_track",0)),0,1)
	menu_paused = bool(cfg.get_value("settings","menu_paused",false))
	menu_motion = bool(cfg.get_value("settings", "menu_motion", true))
	menu_volume = clampf(float(cfg.get_value("settings", "menu_volume", 0.85)), 0.0, 1.0)
	menu_weather = clampi(int(cfg.get_value("settings", "menu_weather", 0)), 0, 2)
	menu_pixel = bool(cfg.get_value("settings", "menu_pixel", true))
	menu_contrast = bool(cfg.get_value("settings", "menu_contrast", false))
	_load_camera_settings(cfg)
	if not playable_levels().has(resume_level):
		resume_level = 0
	# 轻量版不能从老存盘里带一个它根本没有的关卡进来
	if not playable_levels().has(selected_level):
		selected_level = 1

func _load_camera_settings(cfg: ConfigFile) -> void:
	var legacy_motion := CameraMotion.OFF if bool(cfg.get_value("settings", "stable_camera", false)) else CameraMotion.LOW
	camera_motion = int(cfg.get_value("settings", "camera_motion", legacy_motion))
	center_dot = bool(cfg.get_value("settings", "center_dot", true))
	camera_fov = clampf(float(cfg.get_value("settings", "camera_fov", 75.0)), 60.0, 95.0)
