extends LifeLevel
class_name Level31Builder

const CROSS_FROM := 43.8
const CROSS_TO := 55.7
const PRESS_POINT := Vector3(41.1, 1.10, 1.0)
const CLINIC_POINT := Vector3(64.2, 1.28, 1.0)
const CROSS_CHECKPOINT := Vector3(40.6, 0.08, 0.0)
const WALK_SECONDS := 15.5
const LANE_NEAR := 47.7
const LANE_FAR := 52.1
const LANE_MIN_Z := -11.1
const LANE_MAX_Z := 5.25
const CROSS_RAIL_Z := 2.8
const LANE_OPENING_HALF_WIDTH := 1.19
const CLEARING_DISTANCE := 5.03
const Seat := preload("res://scripts/props/rest_seat.gd")
const Elevator := preload("res://scripts/props/clinic_elevator.gd")

enum SignalState { ROAD, CLEARING, WALK }
var signal_state := SignalState.ROAD
var confirmed_clinic := false
var checked_in := false
var branch: StringName = &""
var _time_to_signal := 0.0
var _cars: Array[SilentVehicle] = []
var _incident_delay := 0.0
var _time_warned := false
var _hint_from_people := false
var _was_in_road := false

func build() -> void:
	start_life(11, "去社区卫生服务中心报到。", "今天有预约。先找到有提示音的过街口。")
	remaining = 62.0 if TlaProgress.realism else 84.0
	floor_patch("街区路面", 35, -3, 76, 21, &"concrete")
	wall("内侧边界", 35, -13.6, 76, 0.24)
	wall("外侧边界", 35, 7.6, 76, 0.24)
	wall("起点边界", -2.9, -3, 0.24, 21)
	wall("终点边界", 72.9, -3, 0.24, 21)
	# 米数不同的两条通道从居民区出发，在路口汇合。
	var long_wall := wall("住户楼背", 18, -4.5, 27, 0.35, &"wood")
	register_landmark(long_wall, &"community_wall", "长木墙", "居民区")
	var corner := wall("小院绕行角", 18, -7.65, 0.34, 6.0, &"wood")
	register_landmark(corner, &"yard_corner", "木墙转角", "小院")
	wall("小院花坛边", 27, -10.5, 0.32, 6.0, &"wood")
	var bench := _add_structure("小院长椅", Vector3(23, 0.24, -9.7), Vector3(1.45, 0.48, 0.52), &"wood")
	var seat := Seat.new()
	add_child(seat)
	seat.setup(self, bench)
	counter("快递箱", 10.8, 0.05)
	counter("商街占道架", 21, 0.78, &"metal")
	counter("摊位", 24.5, 3.4)
	_crosswalk_rail("南", CROSS_RAIL_Z)
	_crosswalk_rail("北", -CROSS_RAIL_Z)
	var divider := (LANE_NEAR + LANE_FAR) * 0.5
	wall("护栏外侧封边", divider, 5.2, 0.46, 5.0, &"metal")
	wall("护栏内侧封边", divider, -8.2, 0.46, 11.3, &"metal")
	wall("路口等待区左边", 40.8, -2.8, 3.8, 0.25, &"metal")
	var button := sign_at("过街请求按钮", PRESS_POINT, "摸读过街按钮", request_crossing)
	# 按钮也能用杖敲出轮廓，白杖不承担交通信号。
	button.plate_width = 0.40
	sign_at("居民区路线牌", Vector3(3.1, 1.2, -1.8), "摸读路线牌", func() -> void: answer("贴右手这条商街近些。往左穿小院也能到，清静，就是要绕两个弯。"))
	sign_at("小院出口牌", Vector3(31.0, 1.24, -8.5), "摸读小院出口牌", func() -> void: answer("小院东门。顺坡回到主路，再往前是过街按钮。"))
	walker_at(&"passerby", Vector3(12, 0, 2.2), Vector3(24, 0, 2.2), 0.85, 0.38,
		func() -> void: condition.confirm(0.82, true),
		"过街要先找按钮，听到短促提示音再走。对面先摸卫生服务中心的门牌。我能陪你走到这排店的末尾。想一起走，就再按 E。")
	_add_car(Vector3(LANE_NEAR, 0, LANE_MIN_Z), Vector3(LANE_NEAR, 0, LANE_MAX_Z), 5.0, 0.63, true)
	_add_car(Vector3(LANE_FAR, 0, LANE_MAX_Z), Vector3(LANE_FAR, 0, LANE_MIN_Z), 4.4, 0.08, false)
	wall("商铺东西隔墙", 62, -2.4, 11, 0.24, &"wood")
	wall("诊室外墙", 68.5, 3.8, 8.8, 0.25, &"wood")
	wall("简介店后墙", 64.2, -4.8, 7.5, 0.25, &"wood")
	sign_at("文具铺门牌", Vector3(58.6, 1.28, -1.45), "摸读门牌", func() -> void: answer("文具铺。卫生服务中心还在前面。"))
	sign_at("社区卫生服务中心门牌", CLINIC_POINT, "摸读门牌", _identify_clinic)
	var desk := counter("卫生服务中心报到前台", 70.3, 0.10)
	interaction(desk, Vector3.ZERO, "和前台说话", register_at_desk)
	var annex := Elevator.new()
	add_child(annex)
	annex.setup(self)
	finish_geometry()

func _crosswalk_rail(side: String, z: float) -> void:
	# 护栏到车道口即中断。两车道中间的纵向栏杆限制行人在斑马线以外横穿。
	var spans := [
		Vector2(41.5, LANE_NEAR - LANE_OPENING_HALF_WIDTH),
		Vector2(LANE_NEAR + LANE_OPENING_HALF_WIDTH, LANE_FAR - LANE_OPENING_HALF_WIDTH),
		Vector2(LANE_FAR + LANE_OPENING_HALF_WIDTH, 57.5),
	]
	for i in range(spans.size()):
		var span: Vector2 = spans[i]
		wall("过街护栏%s-%d" % [side, i + 1], (span.x + span.y) * 0.5, z, span.y - span.x, 0.28, &"metal")

func _add_car(a: Vector3, b: Vector3, speed: float, phase: float, audible: bool) -> void:
	var car := SilentVehicle.new()
	car.setup(a, b, speed, &"car", phase)
	car.audible = audible
	car.incident_handler = _incident
	add_child(car)
	_cars.append(car)

func request_crossing() -> void:
	match signal_state:
		SignalState.ROAD:
			signal_state = SignalState.CLEARING
			_time_to_signal = 3.4
			answer("已请求过街。先在缘石内等提示音。", 3.2)
		SignalState.CLEARING:
			answer("请等车辆通过。", 2.0)
		SignalState.WALK:
			answer("现在可以通行。沿两边的护栏直走。", 2.7)

func _open_crossing() -> void:
	signal_state = SignalState.WALK
	_time_to_signal = WALK_SECONDS
	var signal_sound := "res://assets/audio/chime.wav"
	if ResourceLoader.exists(signal_sound, "AudioStream"):
		cue(Vector3(CROSS_TO, 1.2, 0), load(signal_sound) as AudioStream, -13.0)
	else:
		cue(PRESS_POINT, MARKER_CHIME, -11.0)
		cue(Vector3(CROSS_TO, 1.2, 0), MARKER_CHIME, -13.0)
	answer("过街提示：可以通行，沿护栏直走。", 3.8)
	condition.confirm(0.94, true)

func update_life(delta: float) -> void:
	tick_appointment(delta)
	_incident_delay = maxf(0.0, _incident_delay - delta)
	var p := perception.player.global_position
	var in_road := p.x > CROSS_FROM and p.x < CROSS_TO
	if signal_state == SignalState.CLEARING:
		_time_to_signal -= delta
		var clear := true
		for car in _cars:
			# 车尾也要退出护栏之间的过街范围。
			var outside := absf(car.position.z) > CLEARING_DISTANCE
			car.set_crossing_hold(outside)
			clear = clear and outside
		if clear and _time_to_signal <= 0.0:
			_open_crossing()
	elif signal_state == SignalState.WALK:
		_time_to_signal -= delta
		if _time_to_signal <= 0.0 and not in_road:
			signal_state = SignalState.ROAD
			for car in _cars:
				car.set_crossing_hold(false)
	if _was_in_road and p.x >= CROSS_TO:
		_thought_note = "到对面了。先摸门牌，再去前台报到。"
		condition.confirm(0.94, true)
	_was_in_road = in_road
	if not _time_warned and remaining <= 16.0 and not checked_in:
		_time_warned = true
		_thought_note = "时间快到了。来不及就到前台改约。"
	if not _hint_from_people and p.distance_to(Vector3(17.0, 0, 2.0)) < 3.0:
		_hint_from_people = true
		answer("旁边有人放慢脚步。需要的话，可以问他。", 2.9)

func _identify_clinic() -> void:
	confirmed_clinic = true
	answer("社区卫生服务中心。再往里走几步就是前台。", 3.2)

func register_at_desk() -> void:
	if not confirmed_clinic:
		answer("先确认门口的凸字牌。这附近不止一家。")
		return
	if checked_in:
		branch = &"rescheduled"
		TlaNotes.remember("卫生服务中心：错过预约，已改到明早。")
		finish_task("那就明早。我记住怎么来了。")
	elif remaining > 0.0:
		branch = &"on_time"
		TlaNotes.remember("卫生服务中心：赶上预约。")
		finish_task("赶上了。回去时，想顺路给自己做顿饭。")
	else:
		checked_in = true
		_thought_note = "今天的号过了。可以改明早。"
		answer("前台：今天的号过了。明早还有时间。再按 E 确认改约。", 4.9)

func _incident(body: Node3D) -> void:
	if _incident_delay > 0.0 or body != perception.player or completed:
		return
	_incident_delay = 5.0
	perception.interrupt(body.global_position)
	perception.play_collision(body.global_position)
	condition.surprise(0.23)
	body.set_deferred("global_position", CROSS_CHECKPOINT)
	body.set_deferred("velocity", Vector3.ZERO)
	answer("车擦过去了。你退回缘石内，先按按钮等下一次通行。", 3.7)

func information() -> String:
	if checked_in:
		return "下一步：在前台按 E，确认明早的时段。"
	if remaining <= 0.0:
		return "预约已过。到卫生服务中心前台改约。"
	return "预约还剩 %d 秒。路口先按过街按钮。" % ceili(remaining)

func environment_at(p: Vector3) -> Vector2:
	if p.x < 5.0:
		return Vector2(0.12, 0.90)
	if p.z < -4.0 and p.x < 34.0:
		return Vector2(0.11, 0.65)
	if p.x < CROSS_FROM:
		return Vector2(0.82, 0.30)
	if p.x < CROSS_TO:
		return Vector2(0.85 if signal_state != SignalState.WALK else 0.24, 0.20)
	return Vector2(0.33, 0.70)

func tactile_location(p: Vector3) -> Vector3:
	var z := 0.0 if p.z > -4.0 else -12.1
	if absf(p.z - z) <= 0.34:
		return Vector3(snappedf(p.x, 0.24), 0.026, z)
	return Vector3.INF
