extends RefCounted
class_name AudioSpace

# 空间档案：一个空间的声音性格。
#
# 为什么需要这个：在这之前，游戏里所有声音都直连 Master——敲击、脚步、底噪，
# 全部是"贴在你耳朵上的干声"。真实的敲击音永远带着空间的回答：楼道里有短促的
# 硬反射，地下室里是潮湿的闷响，街上几乎没有反射（声音跑掉了），商场大理石
# 地面会拖一条长长的尾巴。
#
# 玩家是盲人。他判断"我在哪儿"靠的就是这个。所以混响在这里不是装饰，
# 是**关卡信息**——同一根盲杖，在楼道和在地铁站敲出来必须是两个世界。
#
# 参数说明（对应 AudioEffectReverb）：
#   room_size  空间体积感 0..1。楼道 0.35、地下室 0.55、街道 0.12、车站 0.85
#   damping    高频吸收 0..1。越大越闷。水泥墙 0.45、瓷砖 0.2、开阔地 0.9
#   wet        混响送回量。街道要低（声音跑掉了），车站要高
#   predelay   首次反射延迟（毫秒）。这是"空间有多大"最直接的线索
#   tone_hz    总线低通截止。地下室潮湿 → 压高频；车站 → 全开
#   air_db     空气吸收补偿：开放空间里远处的高频先没，整体要暗一点

const PROFILES: Dictionary = {
	# 楼道 / 楼梯间：硬墙、小体积、短而亮的反射。
	# 这是 1-1 到 1-3 的主场。predelay 8ms ≈ 2.7m 的往返距离，正是一个楼道宽度。
	&"corridor": {
		"room_size": 0.34,
		"damping": 0.42,
		"wet": 0.24,
		"predelay": 8.0,
		"tone_hz": 16000.0,
		"air_db": 0.0,
	},
	# 地下室：混凝土、积水、没有软装。反射多但被水汽吃掉高频。
	&"basement": {
		"room_size": 0.56,
		"damping": 0.58,
		"wet": 0.30,
		"predelay": 14.0,
		"tone_hz": 11000.0,
		"air_db": -1.5,
	},
	# 后院：半开放。有墙但头顶是天空，声音一半跑掉。
	&"courtyard": {
		"room_size": 0.30,
		"damping": 0.72,
		"wet": 0.13,
		"predelay": 18.0,
		"tone_hz": 13000.0,
		"air_db": -1.0,
	},
	# 街道：开放空间。反射几乎为零——这是玩家最容易"失去空间感"的地方，
	# 所以要靠环境声（车流、人声）补位，而不是靠混响。
	&"street": {
		"room_size": 0.12,
		"damping": 0.88,
		"wet": 0.05,
		"predelay": 34.0,
		"tone_hz": 18000.0,
		"air_db": -2.5,
	},
	# 商场门口：玻璃幕墙 + 大理石地面。硬、亮、拖尾长。
	&"mall": {
		"room_size": 0.74,
		"damping": 0.20,
		"wet": 0.34,
		"predelay": 22.0,
		"tone_hz": 20000.0,
		"air_db": 0.0,
	},
	# 地铁站：最大最深的空间。站台拱顶 + 列车轰鸣。
	&"station": {
		"room_size": 0.88,
		"damping": 0.32,
		"wet": 0.40,
		"predelay": 42.0,
		"tone_hz": 17000.0,
		"air_db": -1.0,
	},
	# 社区里沿用同一套效果器。家具和货架让尾音变短，硬地走廊则留下一点余响。
	# 这些参数为玩法调音，不对应实测的建筑声学标准。
	&"home": {
		"room_size": 0.24, "damping": 0.69, "wet": 0.13,
		"predelay": 6.0, "tone_hz": 14500.0, "air_db": 0.0,
	},
	&"clinic_hall": {
		"room_size": 0.51, "damping": 0.32, "wet": 0.28,
		"predelay": 15.0, "tone_hz": 17800.0, "air_db": 0.0,
	},
	&"shop_hall": {
		"room_size": 0.33, "damping": 0.56, "wet": 0.18,
		"predelay": 9.0, "tone_hz": 15200.0, "air_db": 0.0,
	},
	&"property_hall": {
		"room_size": 0.41, "damping": 0.47, "wet": 0.21,
		"predelay": 11.0, "tone_hz": 16100.0, "air_db": 0.0,
	},
	&"facility_hall": {
		"room_size": 0.29, "damping": 0.23, "wet": 0.30,
		"predelay": 7.0, "tone_hz": 17600.0, "air_db": 0.0,
	},
	&"park": {
		"room_size": 0.19, "damping": 0.82, "wet": 0.06,
		"predelay": 25.0, "tone_hz": 16400.0, "air_db": -1.0,
	},
}

# 关卡 → 空间。和 main.gd 的 _level_id 对齐。
const LEVEL_SPACE: Dictionary = {
	1: &"corridor",
	2: &"corridor",
	3: &"basement",
	4: &"basement",
	5: &"courtyard",
	6: &"street",
	7: &"street",
	8: &"mall",
	9: &"station",
	10: &"street",
	11: &"street",
	12: &"courtyard",
	13: &"courtyard",
	14: &"corridor",
	100: &"street",   # 剧情关：盲道
	101: &"street",   # 剧情关：断头
	102: &"street",   # 剧情关：围堵
}

static func for_level(level_id: int) -> StringName:
	return LEVEL_SPACE.get(level_id, &"corridor")

static func profile(space_id: StringName) -> Dictionary:
	return PROFILES.get(space_id, PROFILES[&"corridor"])
