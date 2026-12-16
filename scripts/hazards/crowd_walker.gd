extends Area3D
class_name CrowdWalker

signal escort_ended(reason: StringName)

# 人流中的一个行人。
#
# 现实依据：地铁站、商场、步行街上，盲人被撞、被推、被人流带着走偏，
# 是比"撞墙"更频繁的事。而且这些碰撞几乎从不道歉——不是恶意，是没人注意到。
#
# 设计上刻意**不致死**：
#   被撞只是被推开半米、偏转几十度，你得重新找方向。
#   但这一关的黄线就在旁边——真正会死的是"被推过黄线"。
#   所以它的作用不是惩罚，是"你不能停在原地想事情"。
#
# 和静音车的关键区别：车无声且致命，人是有脚步声且只推你。
# 一个是危险，一个是麻烦。两者不能混为一谈。

# 行为状态。开发者视图和测试都读它——以前这几个状态散在三个布尔量里，
# 看面板时根本说不清一个人此刻在干什么。
enum State { WALK, PAUSE, ESCORT, ESCORT_WAIT, BLOCKED }

@export var travel_from: Vector3 = Vector3.ZERO
@export var travel_to: Vector3 = Vector3.ZERO
@export var speed: float = 1.3
@export var start_phase: float = 0.0
@export var push_strength: float = 2.2
@export var endpoint_pause := 0.0
var street: StreetPerception

const LINES: Array[String] = [
	"有人从你左边挤过去，肩膀带了你一下。",
	"一只手扶了你一把，没说话，就走了。",
	"人流的节奏和你不一样。你被推着走了两步。",
	"有人说了句'借过'，然后就撞上来了。",
]

var _u: float = 0.0
var _length: float = 1.0
var _line_index: int = 0
var _last_bump_msec: int = 0
var _step_player: AudioStreamPlayer3D
var _step_streams: Array = []
var _next_step_msec: int = 0
var _step_side: bool = false
var _escort_player: FirstPersonPlayer
var _body_shape: BoxShape3D
var _end_wait := 0.0
var _blocked_time := 0.0
var _waiting_for_player := false

# 已经迈出的步数。
# 无窗口模式下没有声音，但"这个人还在走"必须能被验证，
# 否则"陪同的人等你时突然没声音"这类问题只能靠真人戴耳机发现。
var steps_taken := 0

# 行人脚步的播放半径。超出这个距离不播——不是省性能的权宜之计，
# 而是物理正确：站台那么大，30 米外一个人的鞋底声你根本听不见。
# 但 10 米内必须听得到，因为"有人正在靠近"是这一关最需要的信息。
const STEP_AUDIBLE_RANGE: float = 13.0

func setup(from_pos: Vector3, to_pos: Vector3, p_speed: float, p_phase: float = 0.0) -> void:
	travel_from = from_pos
	travel_to = to_pos
	speed = p_speed
	start_phase = clampf(p_phase, 0.0, 1.0)

func _ready() -> void:
	add_to_group("crowd_walkers")
	monitoring = true
	monitorable = false
	collision_layer = 0
	collision_mask = 1  # player
	_length = maxf(travel_from.distance_to(travel_to), 0.01)
	_u = start_phase
	if _length > 0.01:
		global_position = travel_from.lerp(travel_to, _u)
	_build_visual()
	_attach_steps()
	body_entered.connect(_on_body_entered)

# 当前行为状态。
func state() -> State:
	if is_instance_valid(_escort_player):
		return State.ESCORT_WAIT if _waiting_for_player else State.ESCORT
	if _blocked_time > 0.0:
		return State.BLOCKED
	if _end_wait > 0.0:
		return State.PAUSE
	return State.WALK

# 脚步声。
#
# 为什么必须做：这一关的整个设计前提是"人是有声音的，车是没有的"。
# 如果行人也静音，那"静音车"就不再特殊，玩家也没法靠耳朵分辨
# "前面来的是人还是车"——而这是 2-4 站台唯一要教的事。
#
# 每个人一个 3D 音源、独立步频相位：一群人一起走时脚步是错开的，
# 同步的脚步听起来像军队，那是另一个场景。
func _attach_steps() -> void:
	_next_step_msec = Time.get_ticks_msec() + int(randf() * 900.0)
	if DisplayServer.get_name() == "headless":
		return
	AudioBus.build()
	_step_streams = [
		_load_step("res://assets/audio/footstep_hard_soft.wav"),
		_load_step("res://assets/audio/footstep_soft_soft.wav"),
	]
	if _step_streams.is_empty():
		return
	_step_player = AudioStreamPlayer3D.new()
	_step_player.name = "CrowdSteps"
	_step_player.bus = AudioBus.BUS_WORLD
	_step_player.unit_size = 3.0
	_step_player.max_distance = STEP_AUDIBLE_RANGE + 2.0
	_step_player.volume_db = -13.0
	_step_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	add_child(_step_player)
	# 相位错开：每个人起步时间不同，脚步才不会齐成一条线

func _load_step(path: String) -> AudioStreamWAV:
	if not ResourceLoader.exists(path):
		return null
	return load(path) as AudioStreamWAV

# 步频按速度算：走 1.3m/s 的人步频约 1.9 步/秒，一步 0.53 秒。
# 用固定间隔的话，走得快的人会看起来在"飘"。
#
# rate_scale < 1 表示这个人没在正常走（原地等同伴），脚步要慢、要轻，
# 但不能没有——领路的人一旦彻底没声音，跟在后面的盲人就丢了他。
func _tick_steps(rate_scale: float = 1.0, quiet: bool = false) -> void:
	var now := Time.get_ticks_msec()
	if now < _next_step_msec:
		return
	_next_step_msec = now + int(clampf(0.42 / maxf(speed, 0.4), 0.34, 1.10) / maxf(rate_scale, 0.1) * 1000.0)
	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty():
		var d: float = global_position.distance_to((players[0] as Node3D).global_position)
		if d > STEP_AUDIBLE_RANGE:
			return
	steps_taken += 1
	_step_side = not _step_side
	if street != null:
		var foot := global_position + global_basis.x * (0.12 if _step_side else -0.12)
		street.step_at(foot + Vector3.UP * 0.03)
		if _step_player != null:
			_step_player.volume_db = -13.0 + street.step_gain_db(global_position)
	if _step_player == null or _step_streams.is_empty():
		return
	var s: AudioStreamWAV = _step_streams[0 if _step_side else 1]
	if s == null:
		s = _step_streams[0]
	if s == null:
		return
	_step_player.stream = s
	_step_player.pitch_scale = randf_range(0.94, 1.06)
	if quiet:
		_step_player.volume_db -= 7.0
	_step_player.play()

func _build_visual() -> void:
	var pts := PackedVector3Array()
	# 线框人形。不需要脸——黑暗里你也看不清脸，能读出"有个人在动"就够了。
	PropFactory._circle_xy(pts, Vector3(0.0, 1.66, 0.0), 0.15, 12)
	PropFactory._seg(pts, Vector3(0.0, 1.51, 0.0), Vector3(0.0, 1.08, 0.0))
	PropFactory._box(pts, Vector3(0.0, 1.28, 0.0), Vector3(0.34, 0.62, 0.22))
	for z in [-0.09, 0.09]:
		PropFactory._seg(pts, Vector3(0.0, 1.0, z), Vector3(-0.05, 0.04, z))
		PropFactory._seg(pts, Vector3(-0.05, 0.04, z), Vector3(0.10, 0.02, z))
	# 两条胳膊，其中一条常是抬着的（都在看手机）
	PropFactory._seg(pts, Vector3(0.0, 1.42, 0.12), Vector3(0.16, 1.02, 0.18))
	PropFactory._seg(pts, Vector3(0.0, 1.42, -0.12), Vector3(-0.14, 1.06, -0.20))

	var lines := MeshInstance3D.new()
	lines.name = "PropLines"
	EdgeMeshFactory.apply_mesh(lines, EdgeMeshFactory.segments(pts))
	# 行人比结构弱一档：亮到"能看见有个人"，但不会像墙一样抢注意力。
	lines.material_override = EdgeMeshFactory.line_material(
		TlaConfig.visual.wire_hidden.lerp(TlaConfig.visual.wire_lit, 0.30))
	add_child(lines)

	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.55, 1.8, 0.55)
	_body_shape = shape
	cs.shape = shape
	cs.position.y = 0.9
	add_child(cs)

	# 单独给一个极小的实体核：RevealTarget 需要它把"显影强度"落到材质上。
	# 如果直接把线框本身当实体传进去，显影会把线框颜色重新涂一遍，人形就消失了。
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

	var reveal := RevealTarget.new()
	reveal.name = "RevealTarget"
	add_child(reveal)
	reveal.setup(lines, solid, &"carpet", 0.9, Vector3(0.55, 1.8, 0.55))

func _physics_process(delta: float) -> void:
	if _length <= 0.01:
		return
	if is_instance_valid(_escort_player):
		_escort_step(delta)
		return
	if _end_wait > 0.0:
		_end_wait = maxf(0.0, _end_wait - delta)
		return
	var period := 2.0 if street != null else 1.0
	var candidate := _u + speed * delta / _length
	# 路线被静态几何挡住就原地等，绝不穿墙。
	# 现有路线都经过全线段扫掠验证，正常不会触发；
	# 但以后谁改了地图数据，这里是最后一道保险。
	if _blocked_at(_position_at(candidate, period)):
		_blocked_time += delta
		return
	_blocked_time = 0.0
	var before := _u
	_u = candidate
	if endpoint_pause > 0.0 and period > 1.0:
		if before < 1.0 and _u >= 1.0:
			_u = 1.0
			_end_wait = endpoint_pause
		elif before < period and _u >= period:
			_u = period
			_end_wait = endpoint_pause
	_u = fposmod(_u, period)
	var reverse := _u > 1.0
	global_position = travel_from.lerp(travel_to, 2.0 - _u if reverse else _u)
	var dir := travel_direction()
	if dir.length_squared() > 0.001:
		rotation.y = atan2(dir.x, dir.z)
	_tick_steps()

# 行程参数 -> 世界坐标。往返路线在 u>1 之后折返。
func _position_at(u: float, period: float) -> Vector3:
	var wrapped := fposmod(u, period)
	return travel_from.lerp(travel_to, 2.0 - wrapped if wrapped > 1.0 else wrapped)

# 前方这一格能不能站人。只查静态几何：撞玩家是设计，撞墙不是。
func _blocked_at(next: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _body_shape
	query.transform = Transform3D(Basis.IDENTITY, next + Vector3.UP * 0.93)
	query.collision_mask = 1
	var exclude: Array[RID] = []
	for node in get_tree().get_nodes_in_group("player"):
		exclude.append((node as CollisionObject3D).get_rid())
	query.exclude = exclude
	return not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func travel_direction() -> Vector3:
	var direction := (travel_to - travel_from).normalized()
	return -direction if _u > 1.0 else direction

func is_escorting() -> bool:
	return is_instance_valid(_escort_player)

func begin_escort(player: FirstPersonPlayer) -> bool:
	if is_escorting() or _length <= 0.01 or global_position.distance_to(travel_to) < 0.65:
		return false
	_escort_player = player
	_waiting_for_player = false
	if _u > 1.0:
		_u = 2.0 - _u
	return true

func end_escort(reason: StringName) -> void:
	_escort_player = null
	_waiting_for_player = false
	escort_ended.emit(reason)

func _escort_step(delta: float) -> void:
	var distance := global_position.distance_to(_escort_player.global_position)
	if distance > 3.8:
		end_escort(&"left")
		return
	if distance > 1.9:
		# 停下来等你，但脚步不能断：原地挪步的轻响是你唯一还能跟住他的线索。
		_waiting_for_player = true
		_tick_steps(0.45, true)
		return
	_waiting_for_player = false
	var step := minf(1.0, _u + speed * delta / _length)
	var next := travel_from.lerp(travel_to, step)
	if _blocked_at(next):
		_blocked_time += delta
		end_escort(&"blocked")
		return
	_blocked_time = 0.0
	_u = step
	global_position = next
	var direction := travel_direction()
	rotation.y = atan2(direction.x, direction.z)
	_tick_steps()
	if _u >= 1.0:
		end_escort(&"arrived")

func _on_body_entered(body: Node3D) -> void:
	if not body.is_in_group("player") or body == _escort_player or bool(get_meta("managed_contact", false)):
		return
	# 推一下就走，不追、不停、不解释。真实。
	var vel := body as CharacterBody3D
	if vel != null and push_strength > 0.0:
		var away: Vector3 = (body.global_position - travel_from).normalized()
		# 推力主要来自行进方向，带一点侧向 —— 被"挤"比被"顶"更像人流
		var dir: Vector3 = (travel_to - travel_from).normalized()
		var push: Vector3 = (dir * 0.7 + away * 0.3).normalized() * push_strength
		# 走玩家自己的推挤通道：直接加 velocity 会被摩擦在零点几秒内磨光，
		# 实际位移只有十几厘米，"被推开半米"就成了空话。
		if vel.has_method("apply_shove"):
			vel.call("apply_shove", push)
		else:
			vel.velocity += push

	var now := Time.get_ticks_msec()
	if now - _last_bump_msec < 2600:
		return
	_last_bump_msec = now
	# 被撞到的那一下。轻，但必须有——不然玩家只会觉得"我被一股空气推了一下"。
	TlaEvents.impact_hit.emit("bump", 0.22)
	TlaEvents.story_line.emit(LINES[_line_index % LINES.size()], 3.0)
	_line_index += 1
