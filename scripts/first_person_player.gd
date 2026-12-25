extends CharacterBody3D
class_name FirstPersonPlayer
# The scene owns the checkpoint and narrative; this signal records physical accidents only.
signal market_accident(zone: StringName, severe: bool)


# 第一人称玩家：眼高 1.65m、鼠标转向、自然惯性。
# 盲杖是"点地"工具：敲击默认从玩家脚下地面发波，不需要准星对准前方物体。
# 只有精确交互对象（共鸣锁，带 on_probe_strike 方法）才用准星命中点。

@onready var head_camera: Camera3D = $HeadCamera
@onready var visual_camera: Camera3D = $HeadCamera/VisualCamera
@onready var ears: AudioListener3D = $HeadCamera/Ears
@onready var strike_ray: RayCast3D = $HeadCamera/StrikeRay
@onready var ground_ray: RayCast3D = $GroundRay
@onready var probe: ProbeTool = $HeadCamera/ProbeTool

const TAP_COOLDOWN_MSEC: int = 260     # 轻敲：短冷却，可连续点地探路
const HEAVY_COOLDOWN_MSEC: int = 950   # 重敲：距离远，冷却明显更长
# 盲杖落点：身前 0.75m。杖本来就该往前点，反馈也不会被自己的脚挡住。
const STRIKE_REACH: float = 0.75
# 空旷处的短跑有明显收益。急停仍有一小段制动距离，急转和探路也要先减速。
const SPRINT_MULTIPLIER := 2.0
const BRAKE_RATE := 44.0
const TURN_RATE := 1.35
const ProtectiveArm := preload("res://scripts/player/protective_arm.gd")

var _pitch: float = 0.0
var last_strike_point: Vector3 = Vector3.ZERO
var _next_strike_msec: int = 0
var active_touch: ActiveTouch
var checklist: BrailleChecklist
var _checklist_selected := false
var guard_enabled := false
var guarding := false
var _arm: ProtectiveArm
var _held_hazard_id := 0
var _hazard_release_left := 0.0
var _has_bag := false
var bag_stowed := false
# 真实模式的碰撞反馈
var _floor_ray: RayCast3D
var _next_impact_msec: int = 0
var _braking := false
var _announce_stop := false
var _bob_time: float = 0.0
var _visual_stride := 0.0
var _visual_speed := 0.0
var _look_lag := Vector2.ZERO
var _impact_angles := Vector3.ZERO
var _impact_drop := 0.0
var _comfort_breath := 0.0
# 过场动画也由镜头档位统一缩放。单独保存姿态，避免改变玩家真实的朝向。
var story_camera_offset := Vector3.ZERO
var story_camera_angles := Vector3.ZERO
var _sprinting: bool = false
var _impact_lock := 0.0
var _impact_stumble := 0.0
var _market_fall_left := 0.0
var _market_fall_view := 0.0
var _market_head_hits := 0
var _market_failed := false
var _slice_contact_left := 0.0
var _slice_contact_id := 0
var _unresolved_run := Vector2.ZERO
var _step_accum: float = 0.0
var _feet: Array[MeshInstance3D] = []
# 相机原始眼高（1.65）。所有起伏都必须叠在它上面，
# 之前写成 head_camera.position.y = bob，直接把 1.65 覆盖成 0——
# 整个人变成贴着地面滑行的相机，于是"每一关都变小了"。
var _base_cam_height: float = 0.0
var _rest_eye_drop := 0.0

func _ready() -> void:
	add_to_group("player")
	head_camera.fov = TlaProgress.camera_fov
	visual_camera.fov = head_camera.fov
	visual_camera.make_current()
	ears.make_current()
	TlaEvents.impact_hit.connect(react_camera_impact)
	var cfg: TlaPerceptionConfig = TlaConfig.perception
	TlaInput.touch_mode_changed.connect(_set_pointer_mode)
	_set_pointer_mode(TlaInput.touch_enabled())
	strike_ray.enabled = true
	strike_ray.target_position = Vector3(0.0, 0.0, -cfg.strike_ray_length)
	ground_ray.enabled = true
	ground_ray.target_position = Vector3(0.0, -3.0, 0.0)
	_base_cam_height = head_camera.position.y
	active_touch = ActiveTouch.new()
	add_child(active_touch)
	_build_floor_ray()
	_build_feet()

# 自己的脚。低头能看见两个鞋尖轮廓——这是全游戏唯一"你有多大"的参照。
# 没有它，玩家在黑暗里只是一台浮空相机，一块 2m 的告示牌就能让他觉得自己很小。
func _build_feet() -> void:
	var pts := PackedVector3Array()
	var w := 0.052
	var l := 0.132
	pts.append(Vector3(-w, 0.0, -l)); pts.append(Vector3(w, 0.0, -l))
	pts.append(Vector3(w, 0.0, -l)); pts.append(Vector3(w, 0.0, l))
	pts.append(Vector3(w, 0.0, l)); pts.append(Vector3(-w, 0.0, l))
	pts.append(Vector3(-w, 0.0, l)); pts.append(Vector3(-w, 0.0, -l))
	# 鞋头两道横线，让轮廓不是一块方板
	pts.append(Vector3(-w * 0.7, 0.0, l * 0.55)); pts.append(Vector3(w * 0.7, 0.0, l * 0.55))
	for side in [-1.0, 1.0]:
		var mi := MeshInstance3D.new()
		EdgeMeshFactory.apply_mesh(mi, EdgeMeshFactory.segments(pts))
		mi.material_override = EdgeMeshFactory.line_material(Color(0.13, 0.17, 0.19, 1.0))
		add_child(mi)
		mi.position = Vector3(0.115 * side, 0.030, -0.10)
		_feet.append(mi)

func _build_floor_ray() -> void:
	# 脚下材质探测：竖直向下 1.9m，正好从眼高够到地面。
	# 单独一根，不跟 ground_ray 抢位置（那根会被 _strike 挪到身前）。
	_floor_ray = RayCast3D.new()
	_floor_ray.name = "FloorRay"
	_floor_ray.position = Vector3(0.0, -0.2, 0.0)
	_floor_ray.target_position = Vector3(0.0, -1.9, 0.0)
	_floor_ray.collide_with_areas = false
	_floor_ray.enabled = true
	head_camera.add_child(_floor_ray)

# 用 _input 而不是 _unhandled_input。
# 原因：_unhandled_input 只收到"没被 GUI 消费"的事件，而 HUD 里任何一个
# mouse_filter = STOP 的 Control（Label / ColorRect 默认就是 STOP）都会把
# 鼠标移动吃掉。表现就是"鼠标完全转不了视角，只能靠键盘"。
# _input 在 GUI 之前跑，一定拿得到。
func _input(event: InputEvent) -> void:
	# 暂停时一律不碰鼠标。
	#
	# 这是一个真实发生过的 bug：玩家通关后按 ESC 开菜单，点「返回主菜单」，
	# 到了主菜单却发现没有光标。原因是这一行代码——暂停菜单把鼠标设成
	# VISIBLE，玩家点按钮时这个点击事件先被 _input 拿到（它在 GUI 之前跑），
	# 走进下面那个"点一下画面就收回来"的分支，把鼠标重新捕获了。
	# 场景切过去，光标就没了。
	if get_tree().paused:
		return

	# F11 全屏 / 窗口切换
	if event.is_action_pressed("fullscreen"):
		_toggle_fullscreen()
		get_viewport().set_input_as_handled()
		return

	# ESC 交给 PauseMenu（CanvasLayer，PROCESS_MODE_ALWAYS）。
	# 这里如果还抢 _input，暂停菜单永远收不到——因为 _input 先于 _unhandled_input。
	# 浏览器在第一次触摸时可能同时补发一次鼠标点击。触控层已把动作发来，
	# 忽略这份鼠标事件，避免滑动转头变成敲杖，也不要向手机请求锁定指针。
	if TlaInput.touch_enabled() and event is InputEventMouse:
		return
	if not TlaInput.touch_enabled() and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and DisplayServer.get_name() != "headless":
		# 鼠标没捕获时，点一下画面就收回来。比只能按 ESC 直观得多。
		if event is InputEventMouseButton and event.pressed:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()
		return

	if _handle_hand_input(event) or _handle_checklist_input(event):
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("rotate") and not checklist_open():
		_pitch = 0.0
		head_camera.rotation.x = 0.0
		_look_lag.y = 0.0
		TlaEvents.tactile_feedback.emit("头摆正了。")
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		look_by(event.relative)
		return

	if _checklist_selected or Input.is_action_pressed("sweep"):
		return
	if event.is_action_pressed("tap"):
		_try_strike(false)
	elif event.is_action_pressed("heavy_tap"):
		_try_strike(true)

# 鼠标与触屏共用灵敏度、俯仰限制和舒适镜头，声音朝向仍跟着真实头部。
func look_by(relative: Vector2) -> void:
	if get_tree().paused or not is_processing_input() or checklist_open():
		return
	var sensitivity := TlaConfig.perception.mouse_sensitivity
	var yaw_step := -relative.x * sensitivity
	var previous_pitch := _pitch
	rotate_y(yaw_step)
	_pitch = clampf(_pitch - relative.y * sensitivity, -1.35, 1.35)
	head_camera.rotation.x = _pitch
	if not TlaProgress.stable_camera:
		_look_lag.x = clampf(_look_lag.x - yaw_step * 0.25, -0.026, 0.026)
		_look_lag.y = clampf(_look_lag.y - (_pitch - previous_pitch) * 0.25, -0.018, 0.018)

func has_shopping_bag() -> bool:
	return _has_bag

func bag_in_hand() -> bool:
	return _has_bag and not bag_stowed

func set_shopping_bag(carried: bool) -> void:
	# 关卡负责唯一物品的拾取、暂放和交付。收进背包不会新建或交付一份商品。
	if _has_bag == carried:
		return
	_has_bag = carried
	bag_stowed = carried and (_checklist_selected or guarding)
	if carried:
		TlaEvents.tactile_feedback.emit("购物袋收进了背包。" if bag_stowed else "提着购物袋。按 H 可收进背包。")

func _handle_hand_input(event: InputEvent) -> bool:
	if _has_bag and event.is_action_pressed("stow_bag"):
		if _checklist_selected or guarding:
			TlaEvents.tactile_feedback.emit("先按 G 换回盲杖。" if _checklist_selected else "先放下前臂。")
		else:
			bag_stowed = not bag_stowed
			TlaEvents.tactile_feedback.emit("购物袋收进了背包。" if bag_stowed else "从背包里取出了购物袋。")
		return true
	if guard_enabled and event.is_action_pressed("upper_guard"):
		if bag_in_hand():
			TlaEvents.tactile_feedback.emit("手上提着袋子。先按 H 收好。")
		elif _checklist_selected:
			TlaEvents.tactile_feedback.emit("先按 G 收起清单。")
		return true
	return false

func _handle_checklist_input(event: InputEvent) -> bool:
	if not is_instance_valid(checklist):
		return false
	if event.is_action_pressed("checklist_equip"):
		if bag_in_hand():
			TlaEvents.tactile_feedback.emit("腾出手才能摸读，按 H 将袋子收进背包。")
			return true
		_checklist_selected = not _checklist_selected
		probe.visible = not _checklist_selected
		if _checklist_selected:
			TlaEvents.system_message.emit("摸一摸这两行凸点。" if TlaInput.touch_enabled() else "拿出清单。按右键打开。", 5)
		else:
			checklist.close_card()
			TlaEvents.system_message.emit("换回盲杖。", 5)
		return true
	if _checklist_selected and event.is_action_pressed("checklist_page"):
		checklist.toggle_card()
		return true
	if not checklist_open():
		return false
	checklist.handle_read_input(event)
	return event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag \
		or event.is_action("place") or event.is_action("recall") or event.is_action("tap") \
		or event.is_action("heavy_tap")

func checklist_open() -> bool:
	return is_instance_valid(checklist) and checklist.visible

func checklist_selected() -> bool:
	return _checklist_selected

func _set_pointer_mode(touch: bool) -> void:
	if not get_tree().paused:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if touch else Input.MOUSE_MODE_CAPTURED

func _toggle_mouse_capture() -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# 窗口重新获得焦点时自动收回鼠标。
# 全屏切窗口 / Alt+Tab 回来之后，引擎会把 mouse_mode 打回 VISIBLE，
# 不补这一下，玩家回来就发现"鼠标又不灵了"。
#
# 但暂停时不能收：玩家 Alt+Tab 出去再回来，暂停菜单还开着，
# 这时候把鼠标捕获了，菜单就再也点不动了——比"鼠标不灵"更糟。
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		if get_tree() == null or get_tree().paused or TlaInput.touch_enabled():
			return
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# 全屏 / 窗口切换。用 WINDOW_MODE_FULLSCREEN（边框全屏）而不是
# EXCLUSIVE_FULLSCREEN：切换时不会黑屏重设视频模式，Alt+Tab 也不会把桌面分辨率搞乱。
func _toggle_fullscreen() -> void:
	var mode := DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

var listening: bool = false
var condition: LifeCondition

# 被别人推挤时的外部速度（米/秒）。
#
# 以前是直接往 velocity 上加，但 move_toward 会在零点几秒内把它磨光，
# 结果"被推开半米"实际只有十几厘米——这条设计等于没实现。
# 所以推挤单独走一条通道：并进 wish，自己按固定速率衰减。
const SHOVE_DECAY := 4.5
const SHOVE_LIMIT := 3.2
var _shove := Vector3.ZERO

func apply_shove(impulse: Vector3) -> void:
	_shove += Vector3(impulse.x, 0.0, impulse.z)
	if _shove.length() > SHOVE_LIMIT:
		_shove = _shove.normalized() * SHOVE_LIMIT

func _physics_process(delta: float) -> void:
	var cfg: TlaPerceptionConfig = TlaConfig.perception
	var input_vec := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var reading := checklist_open()
	var turn := Input.get_axis("turn_right", "turn_left")
	if not reading and is_processing_input() and turn != 0.0:
		rotate_y(turn * TURN_RATE * delta)
	# 触屏松开摇杆也走同一段制动。刹住后不吃下一次方向输入。
	var stop := Input.is_action_pressed("brake") or reading
	if TlaInput.touch_enabled() and _sprinting and input_vec.is_zero_approx():
		stop = true
	if stop:
		if not _braking:
			_announce_stop = not reading and Vector2(velocity.x, velocity.z).length() > 0.45
		_braking = true
	elif Vector2(velocity.x, velocity.z).is_zero_approx() or not input_vec.is_zero_approx():
		_braking = false
	if _braking:
		input_vec = Vector2.ZERO
	else:
		_announce_stop = false
	var forward := -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := global_transform.basis.x
	right.y = 0.0
	right = right.normalized()

	guarding = guard_enabled and not (_checklist_selected or bag_in_hand()) and Input.is_action_pressed("upper_guard")
	if guarding and _arm == null:
		_arm = ProtectiveArm.new()
		head_camera.add_child(_arm)
	if _arm != null:
		_arm.pose(guarding, delta)
	var trailing := not reading and not guarding and Input.is_action_pressed("trail")
	var sweeping := not _checklist_selected and Input.is_action_pressed("sweep")
	_market_fall_left = maxf(0.0, _market_fall_left - delta)
	_impact_lock = maxf(0.0, _impact_lock - delta)
	_impact_stumble = maxf(0.0, _impact_stumble - delta)
	_slice_contact_left = maxf(0.0, _slice_contact_left - delta)
	if _slice_contact_left == 0.0:
		_slice_contact_id = 0
	var wants_sprint := not _market_failed and _impact_lock == 0.0 and Input.is_action_pressed("sprint") and not (trailing or sweeping or guarding)
	_sprinting = wants_sprint and input_vec.length() > 0.15
	if condition != null:
		_sprinting = _sprinting and condition.can_sprint()
		condition.tick(delta, input_vec.length() > 0.15, _sprinting)

	var speed := cfg.walk_speed
	if trailing or sweeping:
		speed = cfg.drag_speed
	elif guarding:
		speed = cfg.walk_speed * 0.58
	elif _sprinting:
		speed = cfg.walk_speed * SPRINT_MULTIPLIER
	elif listening:
		speed = cfg.walk_speed * 0.55
	# 腿伤了就跑不动也走不快。这一条让"绊倒"有真实代价，
	# 而不只是抖一下镜头。
	if _impact_stumble > 0.0:
		speed *= lerpf(1.0, 0.48, clampf(_impact_stumble / 0.34, 0.0, 1.0))
	if _market_fall_left > 0.0:
		speed = 0.0
	speed *= TlaInjury.limp_scale()
	if condition != null:
		speed *= condition.movement_scale()

	var wish := (right * input_vec.x + forward * (-input_vec.y)).normalized() * speed
	# 摇杆轻推时可以小步接近门牌，键盘满幅移动速度不变。
	if TlaInput.touch_enabled():
		wish *= input_vec.length()
	var rate := cfg.move_acceleration if input_vec.length() > 0.0 else cfg.move_friction
	if _braking or trailing or sweeping or guarding or _market_fall_left > 0.0:
		rate = maxf(rate, BRAKE_RATE)
	if _shove.length_squared() > 0.0004:
		wish += _shove
		rate = maxf(rate, SHOVE_DECAY)
		_shove = _shove.move_toward(Vector3.ZERO, SHOVE_DECAY * delta)

	velocity.x = move_toward(velocity.x, wish.x, rate * delta)
	velocity.z = move_toward(velocity.z, wish.z, rate * delta)
	velocity.y -= 9.8 * delta

	# 记下移动前的速度：撞墙那一帧速度已经被 move_and_slide 吃掉，
	# 事后再读 velocity 永远是 0，判不出撞得多重。
	var pre_vel := velocity
	move_and_slide()

	if not _check_slice_impact(pre_vel, cfg.walk_speed):
		if not guard_enabled or not _check_upper_contact(delta):
			_check_wall_impact(pre_vel)
	_update_footsteps(delta, speed)

	_update_body_pose(delta)
	active_touch.update_contact(self, forward, right, delta, sweeping, trailing)

	# 当前行动状态：只用来给 HUD 闪一下"你现在在做什么"。
	# 不做常驻状态条——常驻就变成仪表盘，而这个游戏没有仪表盘。
	var action: StringName = &"still"
	var actual := Vector2(velocity.x, velocity.z).length()
	var stopped := _announce_stop and actual < 0.05
	if stopped or _impact_lock > 0.0 or reading:
		_announce_stop = false
	if sweeping:
		action = &"sweep"
	elif trailing:
		action = &"trail"
	elif stopped and _impact_lock <= 0.0 and not reading and not is_on_wall():
		action = &"brake"
	elif _sprinting and actual > cfg.walk_speed * 1.04:
		action = &"sprint"
	elif input_vec.length() > 0.15:
		action = &"walk"
	_set_action(action)

# 状态去重：同一个状态不重复发信号，否则 HUD 每帧都在重新淡入。
var _action_state: StringName = &""

func _set_action(state: StringName, force: bool = false) -> void:
	if not force and state == _action_state:
		return
	_action_state = state
	TlaEvents.action_changed.emit(state)

# 标记只说明碰撞体是哪个部位的障碍。实际是否撞上由角色本次移动的碰撞决定。
func _check_slice_impact(pre_vel: Vector3, walk_speed: float) -> bool:
	var flat := Vector2(pre_vel.x, pre_vel.z)
	# 地板和筐边同时相交时，滑动解算偶尔先清空水平速度，下一帧才返回筐的法线。
	# 只在这一帧保留被吞掉的来速，且必须真的撞到实体、朝同侧继续跑才算。
	var prior := _unresolved_run
	_unresolved_run = Vector2.ZERO
	var floor_only := is_on_floor()
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		if hit.get_normal().y < 0.82:
			floor_only = false
		var body := hit.get_collider() as StaticBody3D
		if body == null:
			continue
		var zone := StringName(body.get_meta("sprint_impact_zone", &""))
		# 旧章节的路锥、树池和隔离柱也只在身体真实撞上时结算。
		var legacy_trip := zone == &"" and body.is_in_group("trippable")
		if legacy_trip:
			zone = &"trip"
		if zone not in [&"head", &"chest", &"trip"]:
			continue
		var normal := hit.get_normal()
		# 踩在顶面不等于脚尖踢到边沿。
		if normal.y > 0.82 or normal.y < -0.82:
			continue
		var same_contact := _slice_contact_id == body.get_instance_id()
		if same_contact:
			_slice_contact_left = 0.17
		var horizontal := Vector2(normal.x, normal.z).normalized()
		var into := -flat.dot(horizontal)
		if into > 0.05 and _sprinting:
			into = maxf(into, -prior.dot(horizontal))
		if not same_contact and into > 0.05:
			_slice_contact_id = body.get_instance_id()
			_slice_contact_left = 0.17
			if not _sprinting or into < walk_speed * 1.04:
				if guarding and normal.dot(global_basis.z) > 0.5 and zone != &"trip":
					TlaEvents.tactile_feedback.emit("前臂碰到障碍。停一下，找能绕开的边。")
				else:
					match zone:
						&"head": TlaEvents.tactile_feedback.emit("额前擦到了横杆。")
						&"chest": TlaEvents.tactile_feedback.emit("胸前抵到了架沿。")
						&"trip": TlaEvents.tactile_feedback.emit("脚尖碰到了障碍。" if legacy_trip else "脚尖碰到了低筐。")
				# 轻触只提示，沿用同一碰撞体的去重，不触发受伤事件。
				TlaEvents.market_contact.emit(zone)
			else:
				_apply_slice_impact(zone, into if legacy_trip else 0.0)
		# 单次接触只归一类，不同时结算撞墙或上身碰撞。
		return true
	if floor_only and _sprinting and flat.length() > walk_speed * 1.04 and Vector2(velocity.x, velocity.z).length() < 0.5:
		_unresolved_run = flat
	return false

func _apply_slice_impact(zone: StringName, legacy_trip_speed := 0.0) -> void:
	var kind := "market_head"
	var severity := 0.53
	var line := "额角撞到硬边。我下意识收了下下巴。"
	_impact_lock = 0.82
	_impact_stumble = 0.30
	if zone == &"chest":
		kind = "market_chest"
		severity = 0.43
		line = "胸口顶住了突出的边沿，脚下顿了一下。"
		_impact_lock = 1.0
		_impact_stumble = 0.40
	elif zone == &"trip":
		_market_fall_left = 0.52
		kind = "trip"
		severity = 0.58
		line = "脚尖勾住了什么。我摔了下去，一只手撑住地。"
		_impact_lock = 1.34
		_impact_stumble = 1.02
	if zone == &"head":
		_market_head_hits += 1
		if _market_head_hits >= 3:
			_market_failed = true
			line = "额角又撞了一下。头晕得站不稳，这趟得停下来。"
		elif _market_head_hits == 2:
			line = "额角又撞了一下，头有点晕。我得慢慢站稳。"
			_impact_lock = 1.8
			_impact_stumble = 1.05
	_sprinting = false
	velocity.x *= 0.0 if zone == &"trip" else 0.28
	velocity.z *= 0.0 if zone == &"trip" else 0.28
	TlaEvents.impact_hit.emit(kind, severity)
	TlaEvents.story_line.emit(line, 2.2)
	if legacy_trip_speed > 0.0:
		TlaInjury.apply_impact("trip", legacy_trip_speed)
	elif zone != &"chest":
		market_accident.emit(zone, _market_failed and zone == &"head")

func reset_market_accidents() -> void:
	_market_failed = false
	_unresolved_run = Vector2.ZERO
	_market_head_hits = 0
	_market_fall_left = 0.0
	_market_fall_view = 0.0
	_impact_lock = 0.0
	_impact_stumble = 0.0
	_slice_contact_id = 0
	_slice_contact_left = 0.0

# 只在本次移动真的碰到已标记的高处障碍时处理，同一次贴靠只反馈一次。
func _check_upper_contact(delta: float) -> bool:
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var body := hit.get_collider() as StaticBody3D
		if body == null or not body.has_meta("upper_hazard"):
			continue
		# 滑动解算在接触面上可能隔帧丢失一次碰撞，留一点松手余量。
		_hazard_release_left = 0.16
		if _held_hazard_id == body.get_instance_id():
			return true
		_held_hazard_id = body.get_instance_id()
		var surface := String(body.get_meta("upper_hazard"))
		# 抬臂只护住身体前侧。物理阻挡一直有效，仍需要自行绕过。
		if guarding and hit.get_normal().dot(global_basis.z) > 0.5:
			TlaEvents.impact_hit.emit("wall", 0.09)
			TlaEvents.tactile_feedback.emit("前臂碰到%s，得绕开。" % surface)
		else:
			TlaEvents.impact_hit.emit("bump", 0.48)
			if condition != null:
				condition.surprise(0.16)
			TlaEvents.tactile_feedback.emit("上身碰到%s。按住 B 护住身前。" % surface)
		return true
	_hazard_release_left = maxf(0.0, _hazard_release_left - delta)
	if _hazard_release_left == 0.0:
		_held_hazard_id = 0
	return false

# 撞墙时两种模式都有声音，只有真实模式判定受伤。
func _check_wall_impact(pre_vel: Vector3) -> void:
	if Time.get_ticks_msec() < _next_impact_msec:
		return
	var flat := Vector2(pre_vel.x, pre_vel.z)
	var flat_speed := flat.length()
	# 2.2m/s ≈ 正常走路速度的三分之二。低于这个值只是"擦了一下"，
	# 不该出声——不然贴着墙走会变成一串连续闷响。
	if flat_speed < 2.2:
		return
	var dir := flat.normalized()
	for i in range(get_slide_collision_count()):
		var col := get_slide_collision(i)
		if col == null:
			continue
		var n := col.get_normal()
		if absf(n.y) > 0.6:
			continue  # 地面、台阶的顶面不算撞墙
		var into := -dir.dot(Vector2(n.x, n.z).normalized())
		if into < 0.55:
			continue
		var impact := flat_speed * into
		if impact < 2.0:
			continue
		_next_impact_msec = Time.get_ticks_msec() + 900
		# 撞击声：无论什么模式都要有。这是"你撞到东西了"唯一的听觉证据。
		TlaEvents.impact_hit.emit("wall", clampf((impact - 1.8) / 5.5, 0.12, 1.0))
		if not TlaInjury.realism:
			return
		# 只有跑起来才算"事故"：走路撞墙是一种摩擦，不是受伤。
		if impact < 3.4:
			return
		# 不是每次都撞疼：真实世界里撞一下有时候只是"闷响"，有时候真的眼冒金星。
		if randf() > 0.45:
			return
		TlaInjury.apply_impact("wall", impact)
		TlaEvents.story_line.emit("额头撞在墙上。", 1.8)
		return

# 脚步：按"走过的距离"触发，不按时间。
# 按时间触发的话，慢走时脚步会拖在地上，快跑时又像在抽搐——
# 距离触发才能让"每一步跨多远"这件事听起来是对的。
func _update_footsteps(delta: float, speed: float) -> void:
	if not is_on_floor():
		return
	var flat := Vector2(velocity.x, velocity.z).length()
	if flat < 0.4:
		_step_accum = 0.0
		return
	_step_accum += flat * delta
	# 跛行时步幅变小，所以门槛也跟着变密
	var stride: float = 0.95 if _sprinting else 0.78
	stride *= lerpf(0.65, 1.0, TlaInjury.limp_scale())
	if _step_accum < stride:
		return
	_step_accum = 0.0
	# 脚下材质：这一声是水泥、地毯还是积水，由地面决定而不是由代码决定。
	# 之前整局游戏只有一种鞋底声，玩家永远不知道自己踩在什么上——
	# 而对一个盲人来说，"脚下是什么"是最基本的一条信息。
	TlaEvents.footstep.emit(clampf(flat / 5.2, 0.15, 1.0) * (0.35 if listening else 1.0), _floor_material())

# 独立的地面材质射线。
# 不复用 ground_ray：那根射线在 _strike 里会被挪到身前 0.75m，
# 挪完不还原，脚步就会读到"前面那一步"的材质而不是脚下的。
func _floor_material() -> StringName:
	if _floor_ray == null:
		return &"concrete"
	_floor_ray.force_raycast_update()
	if not _floor_ray.is_colliding():
		return &"concrete"
	var col := _floor_ray.get_collider()
	if col != null and col.has_meta("material_id"):
		return StringName(col.get_meta("material_id"))
	return &"concrete"

func _update_body_pose(delta: float) -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	_bob_time += delta * (2.0 + speed * 1.3) * (0.5 if TlaInjury.limp_scale() < 0.999 else 1.0)
	var seated := condition != null and condition.seated_rest
	_rest_eye_drop = move_toward(_rest_eye_drop, 0.37 if seated else 0.0, delta * 1.5)
	# 坐下属于真实姿态。摸到东西的高度和听声位置随眼高变化。
	head_camera.position.y = _base_cam_height - _rest_eye_drop
	head_camera.rotation.x = _pitch
	_update_feet(speed)

func react_camera_impact(kind: String, severity: float) -> void:
	if TlaProgress.stable_camera:
		return
	var strength := clampf(severity, 0.0, 1.0)
	var angle := Vector3(-0.035, 0.0, 0.019)
	var drop := 0.026
	if kind == "market_head":
		angle = Vector3(-0.047, 0.0, 0.027)
		drop = 0.016
	elif kind == "market_chest":
		angle = Vector3(0.022, 0.0, 0.009)
		drop = 0.044
	elif kind == "bump":
		angle = Vector3(-0.012, 0.0, 0.056)
	elif kind == "trip":
		angle = Vector3(-0.063, 0.0, -0.021)
		drop = 0.06
	_impact_angles = angle * strength
	_impact_drop = drop * strength

func _process(delta: float) -> void:
	# F1 通透模式和老关卡仍可通过 HeadCamera 设置环境。
	if visual_camera.environment != head_camera.environment:
		visual_camera.environment = head_camera.environment
	var strength := TlaProgress.camera_motion_scale()
	_market_fall_view = move_toward(_market_fall_view, 0.42 if _market_fall_left > 0.0 else 0.0, delta * 2.2)
	if strength == 0.0:
		visual_camera.transform = Transform3D.IDENTITY
		_look_lag = Vector2.ZERO
		_impact_angles = Vector3.ZERO
		_impact_drop = 0.0
		return

	var moving := is_physics_processing() and is_on_floor()
	var speed := Vector2(velocity.x, velocity.z).length() if moving else 0.0
	_visual_speed = lerpf(_visual_speed, speed, 1.0 - exp(-10.0 * delta))
	var limp := TlaInjury.limp_scale()
	_visual_stride += delta * (2.0 + _visual_speed * 1.3) * (0.5 if limp < 0.999 else 1.0)
	var stride_weight := clampf(_visual_speed / 3.2, 0.0, 1.6)
	var run_weight := stride_weight if _sprinting else 0.0
	var relaxed_bob := 0.013 * lerpf(1.35, 1.0, limp)
	var bob := sin(_visual_stride) * (relaxed_bob * stride_weight + 0.008 * run_weight)
	var shift := cos(_visual_stride * 0.5) * (0.004 * stride_weight + 0.004 * run_weight)
	var angles := Vector3(0.004 * sin(_visual_stride) * run_weight, 0.0,
		0.011 * cos(_visual_stride * 0.5) * run_weight)

	var tension := condition.tension if condition != null else 0.0
	_comfort_breath += delta * lerpf(1.8, 3.0, tension)
	bob += 0.003 * sin(_comfort_breath) * tension
	if TlaInjury.is_dizzy():
		var amount := TlaInjury.dizzy_amount()
		angles.z += 0.024 * sin(TlaInjury.dizzy_phase() * 2.3) * amount
		bob += 0.010 * sin(TlaInjury.dizzy_phase() * 1.7) * amount

	angles += _impact_angles + Vector3(_look_lag.y, _look_lag.x, 0.0)
	var offset := Vector3(shift, bob - _impact_drop - _market_fall_view, 0.0)
	_look_lag *= exp(-19.0 * delta)
	_impact_angles *= exp(-9.0 * delta)
	_impact_drop *= exp(-9.0 * delta)
	# 所有表现都只写入渲染相机。耳朵、盲杖和射线仍跟随 HeadCamera。
	visual_camera.position = (offset + story_camera_offset) * strength
	visual_camera.rotation = (angles + story_camera_angles) * strength

# 两只脚交替前后：走得快幅度大，站着不动就并拢。
# 这一条不制造任何信息，只负责让"我在走"这件事有个身体在场。
func _update_feet(speed: float) -> void:
	if _feet.size() < 2:
		return
	var amp: float = clampf(speed / 3.2, 0.0, 1.6) * 0.075
	if TlaInjury.limp_scale() < 0.999:
		amp *= 0.6
	var phase: float = sin(_bob_time)
	for i in range(2):
		var sign_i: float = 1.0 if i == 0 else -1.0
		var mi: MeshInstance3D = _feet[i]
		mi.position.z = -0.10 + phase * amp * sign_i
		mi.position.y = 0.030 + maxf(0.0, phase * sign_i) * amp * 0.45

# 玩家按键：轻/重冷却分开——重敲传得远，代价是等待更久。
func _try_strike(is_heavy: bool) -> void:
	var now := Time.get_ticks_msec()
	if now < _next_strike_msec:
		return
	_next_strike_msec = now + (HEAVY_COOLDOWN_MSEC if is_heavy else TAP_COOLDOWN_MSEC)
	_strike(is_heavy)

# 通关 / 死亡时彻底冻结。
# 只停 physics 不够——玩家还能继续敲，波纹照常扩散，
# 但人已经不动了。那种"手还在动、脚不动"的错位很出戏。
func freeze() -> void:
	guarding = false
	if _arm != null:
		_arm.pose(false, 1.0)
	if checklist_open():
		checklist.close_card()
	set_physics_process(false)
	set_process_input(false)
	set_process_unhandled_input(false)

# 截图 / 自动化测试入口：绕过冷却。
func perform_strike(is_heavy: bool) -> void:
	_strike(is_heavy)

func _strike(is_heavy: bool) -> void:
	if condition != null:
		condition.tap(is_heavy)
	_set_action(&"heavy" if is_heavy else &"tap", true)
	# 主路径：盲杖点地。撞击点取身前半步，不是正下方。
	# 正下方的问题很实际：波纹原点、湮灭痕、近场盲区全被自己的脚挡住，
	# 玩家低头也看不全。而杖本来就是往前点的——身前 0.75m 既符合直觉，也让反馈可见。
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	ground_ray.global_position = global_position + fwd * STRIKE_REACH + Vector3.UP * 0.6
	ground_ray.force_raycast_update()
	var point: Vector3 = ground_ray.global_position
	var normal: Vector3 = Vector3.UP
	var collider: Object = null
	if ground_ray.is_colliding():
		point = ground_ray.get_collision_point()
		normal = ground_ray.get_collision_normal()
		collider = ground_ray.get_collider()

	# 精确交互覆盖：准星命中"共鸣锁"这类主动敲击对象时，改用该命中点。
	# 普通墙/地面仍走点地路径，杜绝"必须对准前方才能感知"的老问题。
	strike_ray.force_raycast_update()
	if strike_ray.is_colliding():
		var hit_collider: Object = strike_ray.get_collider()
		if hit_collider != null and (hit_collider.has_method("on_probe_strike") or hit_collider.has_meta("bar_index")):
			point = strike_ray.get_collision_point()
			normal = strike_ray.get_collision_normal()
			collider = hit_collider

	last_strike_point = point

	# 敲在吸音棉上要单独给一次"闷"的动画：没有回弹、发光端熄灭。
	# 不这么做的话，"被棉吃掉"和"根本没敲中"在玩家眼里完全一样。
	var absorbed := false
	if collider != null and collider.has_meta("material_id"):
		var mat := TlaConfig.get_material(StringName(collider.get_meta("material_id")))
		absorbed = mat != null and mat.propagation_multiplier <= 0.0

	probe.play_strike(is_heavy, absorbed)
	TlaEvents.strike_hit.emit(point, normal, collider, is_heavy)
