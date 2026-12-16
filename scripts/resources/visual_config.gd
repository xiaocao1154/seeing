extends Resource
class_name TlaVisualConfig

# 新方向视觉数据资产。旧水墨字段（墨阶/宣纸色/音色）全部作废。
# 第一阶段只用到线框亮度、暗场可见度、出口金色与准星；波纹时序留给第二阶段声呐。

@export var clear_color: Color = Color("#030405")
# 结构实体面：必须近乎纯黑。Godot 的 Color 是线性值，输出时转 sRGB 会把 0.012 抬到约 0.12（≈#1F2023），
# 导致建筑变成比背景亮得多的灰块、压过线框。这里压到 0.0008 级，让"面"融进黑暗、"线"成为唯一可见元素。
@export var dark_surface_color: Color = Color(0.0008, 0.001, 0.0012, 1.0)
@export var wire_dim: Color = Color(0.20, 0.26, 0.29, 1.0)   # 显影中段（线性值）
@export var wire_lit: Color = Color(0.38, 0.66, 0.76, 1.0)
# 未敲击时的结构线色：必须几乎等于背景，让"不敲 = 什么都看不见"。
# 这是盲杖存在的理由——若世界本来就看得见，敲击就只是把同一批线变亮，盲杖毫无意义。
@export var wire_hidden: Color = Color(0.0012, 0.0015, 0.0018, 1.0)
@export var dark_visibility: float = 0.03              # 未感知区域实体面轮廓可见度（压到极低，逼玩家敲击）
@export var sonar_color: Color = Color("#4A9FB5")      # 青蓝声呐
@export var sonar_highlight: Color = Color("#7FC4CE")  # 青蓝高光（定稿）
@export var ring_width: float = 0.18
@export var ring_count: float = 3.0
@export var core_radius: float = 0.25
@export var halo_strength: float = 0.35
@export var decay_power: float = 1.3
@export var fade_distance: float = 30.0
@export var exit_gold: Color = Color("#C8A24A")        # 唯一弱常亮方向标
@export var exit_glow_intensity: float = 0.45
@export var probe_tip_color: Color = Color(0.78, 0.95, 1.0, 1.0)
@export var reticle_color: Color = Color(1.0, 1.0, 1.0, 0.85)

# 波纹时序（第二阶段消费，本阶段先定数据接口）
@export var ripple_expand_time: float = 1.2
@export var ripple_fade_time: float = 0.8
@export var reveal_hold: float = 0.6

# 吸音棉湮灭痕：2.0s = 0.08 fade-in / 1.6 hold / 0.32 fade-out，末端归 0
@export var foam_fade_in: float = 0.08
@export var foam_hold: float = 1.6
@export var foam_fade_out: float = 0.32

func wire_effective_color() -> Color:
	# 注意：dark_visibility 是给后期 Shader 的「显影强弱」，不能直接当线条 alpha。
	# 之前把 0.12 当 alpha，导致边线实际亮度只有 0.02 级，建筑退化成近黑剪影。
	# 线框本身用满 alpha、靠 wire_dim 的低色值保持暗场感，这样才读得出「线」。
	var c := wire_dim
	c.a = 1.0
	return c
