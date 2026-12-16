extends Resource
class_name TlaPerceptionConfig

# 四章 12 关机制不改：感知数值沿用适配规格第 2 节保留清单。
# 只是显影表现从水墨改为青蓝 3D 波纹，数值本身不动。

@export var tap_radius: float = 3.2
@export var heavy_radius: float = 7.0
@export var drag_radius: float = 1.0
@export var wave_speed: float = 4.5
@export var tap_lifetime: float = 1.6
@export var heavy_lifetime: float = 3.2
@export var answer_max_heavy: float = 9.0
@export var answer_max_light: float = 5.6
@export var saturation_max: float = 10.0
@export var saturation_blur_threshold: float = 8.0
@export var saturation_decay_per_sec: float = 1.5

# === 轻重分工（v1.0 设计新增）===
# 重敲的材质衰减指数：轻敲用线性 mult（读得准），重敲用 mult^0.7（推得穿）。
# 结果是"重敲的边际收益随材质变差而上升"——金属 1.6×、地毯 2.9×。
# 好地板不值得用力，坏地板必须用力。
@export_range(0.3, 1.0, 0.05) var heavy_absorption_exponent: float = 0.7
# 重敲的近场过曝半径：圈内环结构被洗白、圈内目标只能 25% 强度显影。
# 这是重敲的信息性代价（不是惩罚），让它和轻敲互补而非包含。
@export_range(0.0, 5.0, 0.1) var blind_radius: float = 2.2
# 盲区内目标的最低显影强度（0 = 完全看不见，1 = 无衰减）
@export_range(0.0, 1.0, 0.05) var blind_reveal_floor: float = 0.25

# 第一人称移动（待灰盒实测）
@export var walk_speed: float = 3.2
@export var drag_speed: float = 1.2
@export var move_acceleration: float = 14.0
@export var move_friction: float = 18.0
@export var eye_height: float = 1.65
@export var mouse_sensitivity: float = 0.0032
@export var strike_ray_length: float = 60.0
