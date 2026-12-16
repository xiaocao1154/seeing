extends Resource
class_name TlaMaterialAcoustic

# 材质声学数据资产（新方向字段）。传播倍率沿用保留清单，其余换成线框/声呐表现参数。

@export var material_id: StringName = &"wood"
@export var display_name: String = "木材"
@export_range(0.0, 5.0, 0.05) var propagation_multiplier: float = 1.0
@export_range(0.0, 1.0, 0.01) var edge_brightness: float = 0.4   # 该材质被波纹扫到时的线框亮度

# 已弃用：色相固定青蓝（美术约束：青蓝是唯一语义色），材质身份改由环结构编码。
# 字段保留仅为兼容旧 .tres 与 test_config 的字段存在性检查，不再参与渲染。
@export var sonar_tint: Color = Color("#4A9FB5")

# 材质导致的波速缩放：speed = wave_speed / ripple_delay_scale。
# 这个字段从第一阶段就写在 .tres 里但从未被读取；现在接上，同时修掉
# "max_radius = min(base*mult, speed*life)" 里金属 ×3 被寿命截断成 ×2.25 的问题。
# 必须 > 0；<= 0 时按 1.0 处理（吸音棉不发波，走不到这里）。
@export var ripple_delay_scale: float = 1.0

@export_range(0.0, 1.0, 0.01) var dark_visibility: float = 0.12  # 暗场中该材质的基础可见度

# === 环结构：材质身份的视觉编码（不改色相，只改环的密度与粗细）===
# 金属密而细、地毯疏而粗、木居中。玩家靠"环有多密、跑得多快"辨认脚下材质。
@export_range(0.0, 4.0, 1.0) var ring_count: float = 2.0        # 同心环数量
@export_range(0.06, 0.5, 0.01) var ring_width: float = 0.18      # 单环宽度（米），越大越疏
# 环缘扰动幅度（米）。只有水用：让环变成微微起伏的波光，
# 否则水的波速 5.0 和木的 4.5 只差 11%，肉眼完全分不出，S1-02 那条水带就白摆了。
@export_range(0.0, 0.2, 0.005) var ring_jitter: float = 0.0
