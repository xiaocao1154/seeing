extends Area3D
class_name SilentVehicle

# 静音车 —— 这一章最核心的现实依据。
#
# 电动两轮车和新能源车在低速时几乎没有可听噪声（燃油车的怠速轰鸣消失了）。
# 中国和欧盟都为此立了低速提示音标准，但路面上的车远没有全部装、装了的也常被关掉。
# 对盲人来说，这不是"有点吵"的问题，是"过街时听不到有人来"的问题。
#
# 玩法上的表达必须诚实：这辆车**不会发出任何声音**。
# 它只在两种情况下进入你的感知：
#   1) 你敲地，波扫到它，线框亮一下——但亮的是它"刚才"的位置，车已经不在了。
#   2) 它撞到你。
# 所以"敲一下看见它"不等于"安全"，这是本关唯一要教的事。

@export var travel_from: Vector3 = Vector3.ZERO
@export var travel_to: Vector3 = Vector3(20.0, 0.0, 0.0)
@export var speed: float = 5.0
@export var kind: StringName = &"scooter"
@export var start_phase: float = 0.0
# 这辆车会不会被听见。
#
# 默认 false（静音）——这一关的主角就是"听不见的车"。
# 但整条街不能全是静音车：如果所有车都没声音，"静音"就不是威胁而是常态，
# 玩家也就学不到"这辆车本来应该有声音"。
# 所以 builder 会把大部分车设成 audible=true，只留一辆真的没有。
# 玩家先建立"车有声"的预期，然后被那辆没有的撞——这才叫恐怖。
@export var audible: bool = false

# 发动机声在过街停让时的音量与音高。
#
# 停住的车还在怠速，仍然必须听得见：玩家在路口等的时候，
# 最需要知道的恰恰是"车在哪、停没停、离我多远"。
# 原来一按住就压到 -17dB，等于在最需要判断车距的几秒里把这条信息掐掉。
const ENGINE_VOLUME_DB := -7.0
const HOLD_VOLUME_DB := -11.0
const HOLD_PITCH_SCALE := 0.82
const LoopPlayback := preload("res://scripts/audio/loop_playback.gd")

var _u: float = 0.0
var _length: float = 1.0
var _dead: bool = false
var incident_handler: Callable
var _crossing_hold := false

func setup(from_pos: Vector3, to_pos: Vector3, p_speed: float, p_kind: StringName,
		p_phase: float = 0.0) -> void:
	travel_from = from_pos
	travel_to = to_pos
	speed = p_speed
	kind = p_kind
	start_phase = clampf(p_phase, 0.0, 1.0)

func _ready() -> void:
	add_to_group("silent_vehicles")
	monitoring = true
	monitorable = false
	collision_layer = 0
	collision_mask = 1  # player
	_length = maxf(travel_from.distance_to(travel_to), 0.01)
	# 没配置起终点就别乱摆：默认值 (0,0,0) 正好是玩家出生点，
	# 摆在那里等于开局白送一次死亡。
	if _length > 0.01:
		_u = start_phase
		global_position = travel_from.lerp(travel_to, _u)
	_build_visual()
	# 视觉建完再连信号：建的过程中不会被自己触发。
	body_entered.connect(_on_body_entered)
	if audible:
		_attach_engine_sound()

# 会响的车。3D 定位 + 多普勒，玩家靠它判断"来车在哪条道、有多快、还要几秒"。
#
# 这是整个第二章唯一一条"能被听出来的危险"，所以它必须做对：
#   · 多普勒走 physics step：车以 5m/s 掠过时，音高变化是玩家最直接的"它在动"的证据
#   · unit_size 8m：一个车道宽度量级，太大会糊到全街，太小会只在你脚边响
#   · 不设 max_distance 上限太低：30m 外的车也应该隐约听得见，那是"路是活的"
func _attach_engine_sound() -> void:
	# headless（自动化验证）下不播：Dummy 音频驱动不推进 playback，
	# 循环流会一直挂在 AudioServer 上，退出时报 ObjectDB 泄漏。
	if DisplayServer.get_name() == "headless":
		return
	AudioBus.build()
	var path := "res://assets/audio/vehicle_%s.wav" % kind
	var loop := LoopPlayback.load_wave(path)
	if loop == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.name = "EngineLoop"
	p.stream = loop
	p.bus = AudioBus.BUS_WORLD
	p.set_meta("orientation_hint", "发动机的低鸣")
	p.unit_size = 8.0
	p.max_distance = 55.0
	p.volume_db = ENGINE_VOLUME_DB
	# 车头方向的声音稍强：这是"从哪边来"最直接的线索
	p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	add_child(p)
	# 不让多辆车在同一个采样点一起响，保留各自的远近和方向。
	p.play(start_phase * loop.get_length() * 0.9)

func _build_visual() -> void:
	var pts := PackedVector3Array()
	var bound := Vector3(1.2, 1.8, 1.2)
	match kind:
		&"car":
			bound = Vector3(4.30, 1.45, 1.92)
			# 车身 + 车顶（对齐真实三厢轿车 4.4×1.78×1.42）
			PropFactory._box(pts, Vector3(0.0, 0.54, 0.0), Vector3(4.24, 0.64, 1.78))
			PropFactory._box(pts, Vector3(-0.12, 1.13, 0.0), Vector3(2.24, 0.58, 1.62))
			for x in [-1.36, 1.36]:
				for z in [-0.86, 0.86]:
					PropFactory._circle_xy(pts, Vector3(x, 0.30, z), 0.30, 14)
			# 前灯两只：唯一"主动"的东西，但它不响，只是亮着
			PropFactory._circle_xy(pts, Vector3(2.10, 0.60, -0.60), 0.12, 10)
			PropFactory._circle_xy(pts, Vector3(2.10, 0.60, 0.60), 0.12, 10)
		_:
			bound = Vector3(1.15, 1.85, 0.85)
			var rear := Vector3(-0.58, 0.28, 0.0)
			var front := Vector3(0.58, 0.28, 0.0)
			for c in [rear, front]:
				PropFactory._circle_xy(pts, c, 0.27, 14)
			# 车身 + 踏板
			PropFactory._box(pts, Vector3(0.0, 0.48, 0.0), Vector3(1.10, 0.16, 0.34))
			# 车把 + 前叉
			PropFactory._seg(pts, front, Vector3(0.50, 1.02, 0.0))
			PropFactory._seg(pts, Vector3(0.50, 1.02, -0.30), Vector3(0.50, 1.02, 0.30))
			# 外卖箱（后座那只箱子，是这类车最常见的身份标记）
			PropFactory._box(pts, Vector3(-0.52, 0.92, 0.0), Vector3(0.40, 0.36, 0.42))
			# 骑手：头 + 躯干 + 抓车把的手臂
			PropFactory._circle_xy(pts, Vector3(-0.06, 1.62, 0.0), 0.13, 12)
			PropFactory._seg(pts, Vector3(-0.06, 1.48, 0.0), Vector3(-0.10, 1.06, 0.0))
			PropFactory._seg(pts, Vector3(-0.10, 1.28, 0.14), Vector3(0.46, 1.04, 0.22))
			PropFactory._seg(pts, Vector3(-0.10, 1.28, -0.14), Vector3(0.46, 1.04, -0.22))

	var lines := MeshInstance3D.new()
	lines.name = "PropLines"
	EdgeMeshFactory.apply_mesh(lines, EdgeMeshFactory.segments(pts))
	lines.material_override = EdgeMeshFactory.line_material(TlaConfig.visual.wire_hidden)
	add_child(lines)

	var solid := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	EdgeMeshFactory.apply_mesh(solid, bm)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = TlaConfig.visual.dark_surface_color
	solid.material_override = sm
	solid.scale = Vector3(0.01, 0.01, 0.01)
	add_child(solid)

	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = bound
	cs.shape = shape
	add_child(cs)

	var reveal := RevealTarget.new()
	reveal.name = "RevealTarget"
	add_child(reveal)
	reveal.setup(lines, solid, &"metal", bound.length() * 0.5, bound)

	# set_meta 必须在 setup 之后：声呐读 material_id 决定波速和环密度
	set_meta("material_id", &"metal")

func _physics_process(delta: float) -> void:
	if _length <= 0.01 or _crossing_hold:
		return
	_u += speed * delta / _length
	# 跑到尽头就回到起点重新来——单行道不该掉头。
	# 端点离玩家 20 米开外，又是黑的，这一下"瞬移"看不见；比让车原地掉头真实得多。
	if _u > 1.0:
		_u -= 1.0
	global_position = travel_from.lerp(travel_to, _u)
	# 车头朝行驶方向。模型沿本地 +X 建模，所以要把 +X 转到 dir 上：
	# 绕 Y 转 θ 时 +X → (cosθ, 0, -sinθ)，反解即 atan2(dir.x, dir.z) - π/2。
	var dir: Vector3 = (travel_to - travel_from).normalized()
	if dir.length_squared() > 0.001:
		rotation.y = atan2(dir.x, dir.z) - PI * 0.5

func _on_body_entered(body: Node3D) -> void:
	if _dead or not body.is_in_group("player"):
		return
	if incident_handler.is_valid():
		incident_handler.call(body)
		return
	_dead = true
	# 死因不给"被车撞了"这种泛泛的话。要点在于：它本来就没打算让你听见。
	TlaEvents.player_died.emit("它没有声音。轮胎擦过地面的那一下，太晚了。", "vehicle")

func set_crossing_hold(hold: bool) -> void:
	if hold == _crossing_hold:
		return
	_crossing_hold = hold
	var engine := get_node_or_null("EngineLoop") as AudioStreamPlayer3D
	if engine != null:
		engine.pitch_scale = HOLD_PITCH_SCALE if hold else 1.0
		engine.volume_db = HOLD_VOLUME_DB if hold else ENGINE_VOLUME_DB

func is_waiting_at_crossing() -> bool:
	return _crossing_hold
