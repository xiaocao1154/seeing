extends Node3D
class_name SonarSystem

# 声呐：准星射线撞击点 → 琥珀色 3D 波纹 → 波前扫到结构 → 显影 + 回波反弹 → 褪回黑暗。
#
# 三件事：
# 1) 普通敲击：波纹以撞击点为圆心扩散；扫到的结构线框抬亮（轮廓），
#    并把接触点写进 shader 的 u_collision_points，再推进 u_echo_return
#    让一圈细环从波前往回收缩——这就是"碰到实体反弹回来"的可见证据。
# 2) 金属导体：敲击 ConductorPipe 时波头沿管轴跑到远端（穿吸音棉不中断），
#    远端 conduction_finished → 只由导声显影的墙后目标（锁/门）亮起。
# 3) 吸音棉：脉冲立即终止，无回波，只留 2.0s 湮灭痕（不描绘墙形）。

const ECHO_SHADER: Shader = preload("res://shaders/darkwire_echo.gdshader")
const MAX_COLLISION_POINTS: int = 4
const ECHO_RETURN_DELAY: float = 0.18   # 首次碰撞后多久开始回缩
const ECHO_RETURN_TIME: float = 0.65    # 回缩持续时长

var _pulses: Array = []
# 新脉冲先入待定队列，帧末统一并入 _pulses。
# 原因：_process 遍历 _pulses 时，_reveal_targets 之外的导声抵达回调可能新建脉冲。
# 直接 append 等于在遍历中扩容数组，保留队列是为了以后加零延迟派生时不会同帧递归。
var _pending_pulses: Array = []
var _traces: Array = []
var _saturation: float = 0.0
# 同时存在的波纹上限。加法混合下每多一道波就多一层亮度，
# 连敲几下就能把整间屋子洗白。超限时淘汰最老的一道。
const MAX_ACTIVE_PULSES: int = 6
var _plane_mesh: PlaneMesh
var _trace_mesh: QuadMesh
var _trace_texture: GradientTexture2D
var street: StreetPerception

func bell_echo(at: Vector3) -> void:
	_spawn_pulse(at, Vector3.UP, 6.0 * TlaInjury.hearing_scale(), 1.7, 1.0, false, 0.0)

func _ready() -> void:
	add_to_group("bell_listener")
	_plane_mesh = PlaneMesh.new()
	_plane_mesh.size = Vector2(70.0, 70.0)
	_trace_mesh = QuadMesh.new()
	_trace_mesh.size = Vector2(0.9, 0.9)
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	grad.offsets = PackedFloat32Array([0.0, 1.0])
	_trace_texture = GradientTexture2D.new()
	_trace_texture.gradient = grad
	_trace_texture.width = 64
	_trace_texture.height = 64
	_trace_texture.fill = GradientTexture2D.FILL_RADIAL
	_trace_texture.fill_from = Vector2(0.5, 0.5)
	_trace_texture.fill_to = Vector2(0.5, 0.0)
	TlaEvents.strike_hit.connect(_on_strike_hit)
	TlaEvents.conduction_finished.connect(_on_conduction_finished)

func _on_strike_hit(point: Vector3, normal: Vector3, collider: Object, is_heavy: bool) -> void:
	var mat_id: StringName = &"wood"
	if collider != null and collider.has_meta("material_id"):
		mat_id = StringName(collider.get_meta("material_id"))
	var mat := TlaConfig.get_material(mat_id)
	var cfg: TlaPerceptionConfig = TlaConfig.perception
	var mult := mat.propagation_multiplier if mat != null else 1.0

	_add_saturation(4.0 if is_heavy else 1.0)

	# 顺序很重要：先判吸音棉，再找导体。
	# 物理上说得通——棉把声波吃在脚下，根本传不到管壁，管子自然激不起来。
	# 玩法上是 1-1 的关键一步：玩家走进棉区敲一下，什么都没有；退半步踩回木地板，
	# 同一根管子就通了。"棉上无效"本身就是那句提示，不需要文字。
	if mult <= 0.0:
		_spawn_trace(point, normal)
		return

	# 金属导体：盲杖点地时，若撞击点靠近管口，声波会耦合进金属管沿轴传导。
	# 不再要求准星命中管子——那是"往前敲"的旧逻辑，与点地盲杖矛盾。
	var conductor: Node3D = _nearby_conductor(point)
	if conductor != null:
		_conduct(conductor, point)
		return

	var base := cfg.heavy_radius if is_heavy else cfg.tap_radius
	var life := cfg.heavy_lifetime if is_heavy else cfg.tap_lifetime

	# 轻敲用线性衰减（读得准），重敲用指数压缩（推得穿）。
	# 这一条是"轻重分工"的支点：重敲的边际收益随材质变差而上升，
	# 金属 1.6×、水 1.9×、木 2.2×、地毯 2.9×——好地板不必用力，坏地板必须用力。
	var speed := _material_wave_speed(cfg, mat)
	# 头部受伤后的听力衰减乘在这里：耳鸣、听见但分不清远近。
	# 不做到"完全听不见"——那样只会让玩家茫然，而不是感到脆弱。
	var max_radius := strike_radius(mat, is_heavy) * TlaInjury.hearing_scale()

	_spawn_pulse(point, normal, max_radius, life, 1.25 if is_heavy else 1.0, false, 0.0,
		_material_profile(mat, speed, is_heavy))

# 纯计算入口：给定材质与力度，返回这一敲的有效半径。
# _on_strike_hit 与 tools/diag_radii.gd 都走这里，所以文档里的数值表
# 和实际跑出来的数值不可能对不上——想改平衡就改这里，一处生效。
func strike_radius(mat: TlaMaterialAcoustic, is_heavy: bool) -> float:
	var cfg: TlaPerceptionConfig = TlaConfig.perception
	var mult := mat.propagation_multiplier if mat != null else 1.0
	if mult <= 0.0:
		return 0.0
	var base := cfg.heavy_radius if is_heavy else cfg.tap_radius
	var life := cfg.heavy_lifetime if is_heavy else cfg.tap_lifetime
	var effective := mult if not is_heavy else pow(mult, cfg.heavy_absorption_exponent)
	var speed := _material_wave_speed(cfg, mat)
	return minf(base * effective, speed * life)

# 材质 → 波速。ripple_delay_scale 从第一阶段就写在 .tres 里但从未被读取，
# 现在接上：值越大波越慢（地毯 1.8），越小波越快（金属 0.8）。
# <= 0 视为不传播（吸音棉），按 1.0 兜底避免除零。
func _material_wave_speed(cfg: TlaPerceptionConfig, mat: TlaMaterialAcoustic) -> float:
	if mat == null:
		return cfg.wave_speed
	var scale := mat.ripple_delay_scale
	if scale <= 0.01:
		return cfg.wave_speed
	return cfg.wave_speed / scale

# 材质 → 环结构。色相固定青蓝（美术约束），材质身份只由环的密度/粗细/速度编码。
# 玩家靠"环有多密、跑得多快"辨认脚下是金属还是地毯，不需要任何 HUD。
func _material_profile(mat: TlaMaterialAcoustic, speed: float, is_heavy: bool) -> Dictionary:
	var rings := 2.0
	var width := 0.18
	var jitter := 0.0
	if mat != null:
		rings = mat.ring_count
		width = mat.ring_width
		jitter = mat.ring_jitter
	if is_heavy:
		# 重敲的环略粗，和轻敲在形态上再拉开一档
		width *= 1.15
	return {
		"speed": speed,
		"ring_count": rings,
		"ring_width": width,
		"ring_jitter": jitter,
		"blind_radius": TlaConfig.perception.blind_radius if is_heavy else 0.0,
		"is_heavy": is_heavy,
	}

# 找点地位置附近的金属管：盲杖敲地，声波沿地面传到管口耦合进去。
# 判定用管子的两端点，取**最近**的一根。
#
# 旧实现是"遍历到第一根满足距离的就返回"——单管场景没问题，多管必然误触：
# 谁先被 add_child 谁赢，玩家完全无法选择。1-2 有两根管子（一根通向门、
# 一根通向死墙），所以必须改成按距离排序，让"站得离哪根近就敲哪根"成立。
const CONDUCTOR_REACH: float = 2.6

func _nearby_conductor(point: Vector3) -> Node3D:
	var best: Node3D = null
	var best_dist: float = CONDUCTOR_REACH
	for node in get_tree().get_nodes_in_group("conductors"):
		var pipe := node as Node3D
		if pipe == null:
			continue
		var a: Vector3
		var b: Vector3
		if pipe.has_method("world_start") and pipe.has_method("world_end"):
			a = pipe.call("world_start")
			b = pipe.call("world_end")
		elif pipe.has_meta("conductor_ends"):
			var ends_variant: Variant = pipe.get_meta("conductor_ends")
			var ends: PackedVector3Array = ends_variant
			if ends.size() < 2:
				continue
			a = pipe.to_global(ends[0])
			b = pipe.to_global(ends[1])
		else:
			continue
		# 点到线段的距离：站在管子任意一段旁边点地都能耦合。
		var ab: Vector3 = b - a
		var ap: Vector3 = point - a
		var t: float = clampf(ap.dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		var closest: Vector3 = a + ab * t
		# 只比水平距离：盲杖敲的是地面，管子架在 1.65m 高处，高度差不该算进去。
		var flat_dist: float = Vector2(closest.x - point.x, closest.z - point.z).length()
		if flat_dist < best_dist:
			best_dist = flat_dist
			best = pipe
	return best
	return null

# 金属管导声：让 ConductorPipe 自身跑一道可见波头。
# 真正抵达远端的显影在 _on_conduction_finished 里做。
func _conduct(body: Node3D, hit_point: Vector3) -> void:
	# 触发管道自带波头动画（抵达时它会发 conduction_finished）。
	if body.has_method("trigger_conduction"):
		body.call("trigger_conduction", hit_point)

	# 只在敲击点留一道弱波表示"声波耦合进去了"。
	# 原来沿管生成 8 道分段脉冲，但 ConductorPipe 自己已经有波头 + 拖尾，
	# 等于同一件事画了两遍；加法混合下还会把整条管子烧成白墙。
	# 现在"沿管推进"完全交给管道自身的波头，这里只负责管口的起手反馈。
	_spawn_pulse(hit_point, Vector3.UP, 1.6, 1.2, 0.55, true, 0.0)

# 导声抵达墙后：生成一股强显影脉冲，只负责把 requires_conduction 的锁/门点亮。
func _on_conduction_finished(far_point: Vector3) -> void:
	var cfg: TlaPerceptionConfig = TlaConfig.perception
	var base := cfg.heavy_radius
	_spawn_pulse(far_point, Vector3.UP, base * 0.42, 2.6, 1.35, true, 0.0)
	TlaEvents.system_message.emit("声音从那头出来了。", 8)

func _spawn_pulse(origin: Vector3, normal: Vector3, max_radius: float, life: float,
		strength: float, conductor: bool, delay: float, profile: Dictionary = {}) -> Dictionary:
	# profile 为空时退回全局视觉参数（导声分段脉冲、回波都走这条兜底路径）。
	var ring_count: float = TlaConfig.visual.ring_count
	var ring_width: float = TlaConfig.visual.ring_width
	var speed: float = TlaConfig.perception.wave_speed
	var blind: float = 0.0
	var jitter: float = 0.0
	var is_heavy: bool = false
	if not profile.is_empty():
		ring_count = float(profile.get("ring_count", ring_count))
		ring_width = float(profile.get("ring_width", ring_width))
		speed = float(profile.get("speed", speed))
		blind = float(profile.get("blind_radius", 0.0))
		jitter = float(profile.get("ring_jitter", 0.0))
		is_heavy = bool(profile.get("is_heavy", false))

	var node := MeshInstance3D.new()
	node.name = "EchoPulse"
	node.mesh = _plane_mesh
	var shader_mat := ShaderMaterial.new()
	shader_mat.shader = ECHO_SHADER
	shader_mat.set_shader_parameter("u_sonar_color", TlaConfig.visual.sonar_color if street == null else Color("#bf904e"))
	shader_mat.set_shader_parameter("u_sonar_highlight", TlaConfig.visual.sonar_highlight if street == null else Color("#ffe1a2"))
	shader_mat.set_shader_parameter("u_ring_width", ring_width)
	shader_mat.set_shader_parameter("u_ring_count", ring_count)
	shader_mat.set_shader_parameter("u_ring_jitter", jitter)
	shader_mat.set_shader_parameter("u_blind_radius", blind)
	shader_mat.set_shader_parameter("u_core_radius", TlaConfig.visual.core_radius)
	shader_mat.set_shader_parameter("u_halo_strength", TlaConfig.visual.halo_strength)
	shader_mat.set_shader_parameter("u_decay_power", TlaConfig.visual.decay_power)
	shader_mat.set_shader_parameter("u_fade_distance", TlaConfig.visual.fade_distance)
	shader_mat.set_shader_parameter("u_plane_normal", normal)
	shader_mat.set_shader_parameter("u_collision_points", PackedVector3Array([
		Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO
	]))
	shader_mat.set_shader_parameter("u_collision_count", 0)
	shader_mat.set_shader_parameter("u_echo_return", 0.0)
	shader_mat.set_shader_parameter("u_origin", origin)
	shader_mat.set_shader_parameter("u_current_radius", 0.0)
	shader_mat.set_shader_parameter("u_max_radius", max_radius)
	shader_mat.set_shader_parameter("u_remaining_life", life)
	shader_mat.set_shader_parameter("u_total_life", life)
	shader_mat.set_shader_parameter("u_strength", strength)
	node.material_override = shader_mat
	add_child(node)
	# 贴地：shader 按平面内距离算半径，墙法线水平时环自动立起来（u_plane_normal 生效）。
	node.global_position = Vector3(origin.x, origin.y + 0.12, origin.z)

	_pending_pulses.append({
		"origin": origin,
		"age": 0.0,
		"delay": delay,
		"radius": 0.0,
		"max_radius": max_radius,
		"total_life": life,
		"strength": strength,
		"speed": speed,
		"blind_radius": blind,
		"is_heavy": is_heavy,
		"node": node,
		"shader": shader_mat,
		"conductor": conductor,
		"hit": {},
		"collision_points": PackedVector3Array([
			Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO
		]),
		"collision_count": 0,
		"echo_active": false,
		"echo_start_age": -1.0,
		"echo_return": 0.0,
	})
	return _pending_pulses[_pending_pulses.size() - 1]

func _process(delta: float) -> void:
	var cfg: TlaPerceptionConfig = TlaConfig.perception
	var dead: Array = []
	for pulse in _pulses:
		var delay: float = pulse["delay"]
		if delay > 0.0:
			pulse["delay"] = delay - delta
			continue
		pulse["age"] = float(pulse["age"]) + delta
		var age: float = pulse["age"]
		# 每道波用自己的速度：金属快、地毯慢。材质辨识靠的就是这个。
		var speed: float = float(pulse.get("speed", cfg.wave_speed))
		var radius: float = minf(pulse["max_radius"], speed * age)
		pulse["radius"] = radius
		var remaining: float = maxf(0.0, float(pulse["total_life"]) - age)
		var shader_mat: ShaderMaterial = pulse["shader"]
		shader_mat.set_shader_parameter("u_origin", pulse["origin"])
		shader_mat.set_shader_parameter("u_current_radius", radius)
		shader_mat.set_shader_parameter("u_remaining_life", remaining)
		shader_mat.set_shader_parameter("u_saturation", _saturation)

		# 回波反弹进度：首次碰撞后开始，把收缩环参数送进 shader。
		if bool(pulse["echo_active"]):
			var start_age: float = pulse["echo_start_age"]
			var raw: float = clampf((age - start_age - ECHO_RETURN_DELAY) / ECHO_RETURN_TIME, 0.0, 1.0)
			pulse["echo_return"] = raw
			shader_mat.set_shader_parameter("u_echo_return", raw)
			shader_mat.set_shader_parameter("u_collision_points", pulse["collision_points"])
			shader_mat.set_shader_parameter("u_collision_count", pulse["collision_count"])

		_reveal_targets(pulse, radius, age)
		if age >= float(pulse["total_life"]) and radius >= float(pulse["max_radius"]) - 0.001:
			dead.append(pulse)
	for pulse in dead:
		var node: MeshInstance3D = pulse["node"]
		node.queue_free()
		_pulses.erase(pulse)

	# 帧末并入本帧新建的脉冲，避免在遍历中扩容。
	if not _pending_pulses.is_empty():
		_pulses.append_array(_pending_pulses)
		_pending_pulses.clear()

	# 连敲时按先进先出淘汰最老的波。加法混合没有"自然上限"，
	# 不设这道闸，狂敲几下就能把整个房间刷成白屏。
	if _pulses.size() > MAX_ACTIVE_PULSES:
		var excess: int = _pulses.size() - MAX_ACTIVE_PULSES
		for i in range(excess):
			var old_node: Node3D = _pulses[i]["node"]
			if is_instance_valid(old_node):
				old_node.queue_free()
		_pulses = _pulses.slice(excess)

	_update_traces(delta)
	_saturation = maxf(0.0, _saturation - cfg.saturation_decay_per_sec * delta)

func _reveal_targets(pulse: Dictionary, radius: float, age: float) -> void:
	var hit: Dictionary = pulse["hit"]
	var conductor: bool = pulse["conductor"]
	var blind: float = float(pulse.get("blind_radius", 0.0))
	var is_heavy: bool = bool(pulse.get("is_heavy", false))
	var floor_strength: float = TlaConfig.perception.blind_reveal_floor
	for node in get_tree().get_nodes_in_group("reveal_targets"):
		var target := node as RevealTarget
		if target == null or hit.has(target):
			continue

		# 可见性三分支，比串一串 continue 好读：
		#   导声波头 —— 墙后什么都能照到（1-1 的棉墙谜题靠这个）
		#   重敲穿薄壁 —— 只能看到轮廓（1-2 用来提前告诉你"后面有门"）
		#   普通波扫到 —— 正常显影
		var visible := false
		var weak := false
		if conductor:
			visible = true
		elif target.penetrable_by_heavy and is_heavy:
			visible = true
			# 靠穿透看到的，如果它本来还要导声才该显影，那就只给轮廓
			weak = target.requires_conduction
		elif not target.requires_conduction:
			visible = true
		if not visible:
			continue

		var dist: float = target.distance_from(pulse["origin"])
		if dist > radius:
			continue
		# 重敲的近场过曝：盲区内的目标只能弱显影。
		var strength := 1.0
		if blind > 0.0 and dist < blind:
			strength = lerpf(floor_strength, 1.0, clampf(dist / maxf(blind, 0.01), 0.0, 1.0))
		if weak:
			strength = minf(strength, 0.38)
		if street != null:
			var origin: Vector3 = pulse["origin"]
			var surface := _closest_surface_point(target, origin)
			var body := target.get_parent() as CollisionObject3D
			if not street.can_reach(origin + Vector3.UP * 0.12, surface + Vector3.UP * 0.04, body):
				continue
			strength *= street.echo_strength() * lerpf(1.0, 0.48, clampf(dist / float(pulse["max_radius"]), 0.0, 1.0))
		hit[target] = true
		target.trigger(strength)
		if street != null and strength > 0.25 and street.player != null and street.player.condition != null:
			street.player.condition.confirm(strength)
		_register_collision(pulse, target, age)

# 记录波前接触到的表面点：写进 shader 做接触高亮，并启动回缩环。
func _register_collision(pulse: Dictionary, target: RevealTarget, age: float) -> void:
	var surface_point: Vector3 = _closest_surface_point(target, pulse["origin"])
	var pts: PackedVector3Array = pulse["collision_points"]
	var cnt: int = pulse["collision_count"]
	if cnt < MAX_COLLISION_POINTS:
		pts[cnt] = surface_point
		pulse["collision_points"] = pts
		pulse["collision_count"] = cnt + 1
	if not bool(pulse["echo_active"]):
		pulse["echo_active"] = true
		pulse["echo_start_age"] = age
	# "撞到实体"的证据由同一道波内的收缩环（u_echo_return）表达。
	# 以前每个碰撞目标还会各生成一圈独立回程波，敲到 4 个目标就是 4 层额外
	# 叠加，加法混合下正面糊成一片白。同类信息只画一次。

func _closest_surface_point(target: RevealTarget, world_point: Vector3) -> Vector3:
	var local := target.to_local(world_point)
	var half := target.size * 0.5
	var closest := Vector3(
		clampf(local.x, -half.x, half.x),
		clampf(local.y, -half.y, half.y),
		clampf(local.z, -half.z, half.z)
	)
	return target.to_global(closest)

func _spawn_trace(point: Vector3, normal: Vector3) -> void:
	var node := MeshInstance3D.new()
	node.name = "FoamTrace"
	node.mesh = _trace_mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = _trace_texture
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	node.material_override = mat
	add_child(node)
	# 抬到 0.45m 高：湮灭痕贴在脚边地面时，正前方视线（俯角 ≤20°）根本看不到，
	# 玩家会以为"什么都没发生"而不是"声音被吃掉了"。抬高后低头就能看见。
	node.global_position = point + normal * 0.05 + Vector3.UP * 0.45
	_traces.append({
		"node": node,
		"mat": mat,
		"age": 0.0,
		"fade_in": TlaConfig.visual.foam_fade_in,
		"hold": TlaConfig.visual.foam_hold,
		"fade_out": TlaConfig.visual.foam_fade_out,
	})

func _update_traces(delta: float) -> void:
	var dead: Array = []
	for trace in _traces:
		trace["age"] = float(trace["age"]) + delta
		var t: float = trace["age"]
		var fi: float = trace["fade_in"]
		var hold: float = trace["hold"]
		var fo: float = trace["fade_out"]
		var alpha := 0.0
		if t < fi:
			alpha = t / maxf(fi, 0.001)
		elif t < fi + hold:
			alpha = 1.0
		elif t < fi + hold + fo:
			alpha = 1.0 - (t - fi - hold) / maxf(fo, 0.001)
		var mat: StandardMaterial3D = trace["mat"]
		var c := TlaConfig.visual.sonar_color
		c.a = clampf(alpha, 0.0, 1.0) * 0.35
		mat.albedo_color = c
		if t >= fi + hold + fo:
			dead.append(trace)
	for trace in dead:
		var node: MeshInstance3D = trace["node"]
		node.queue_free()
		_traces.erase(trace)

func _add_saturation(amount: float) -> void:
	var cfg: TlaPerceptionConfig = TlaConfig.perception
	_saturation = clampf(_saturation + amount, 0.0, cfg.saturation_max)

func current_saturation() -> float:
	return _saturation
