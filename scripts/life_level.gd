extends StructureBuilder
class_name LifeLevel

const REACH := 1.85
const FOOT_SHADOW_STEP := 0.21
const MARKER_CHIME := preload("res://assets/audio/chime.wav")

var perception: StreetPerception
var condition := LifeCondition.new()
var start := Vector3(1.4, 0.08, 0.0)
var level_id := 0
var task := ""
var completed := false
var rest_exit: Callable
var _points: Array[Dictionary] = []
var _selected: Dictionary = {}
var _trail_clock := 0.0
var _last_mark := Vector3(-100, 0, 0)
var _thought_note := ""
var _landmarks: Dictionary = {}
var _remembered: Dictionary = {}
var _last_landmark: StringName = &""
var _touching_landmark: StringName = &""
var _guide_offer: CrowdWalker
var _offer_until := 0
var remaining := 0.0

func tick_appointment(delta: float) -> void:
	remaining = maxf(0.0, remaining - delta)

func start_life(id: int, goal: String, thought: String) -> void:
	level_id = id
	add_to_group("life_levels")
	task = goal
	_thought_note = thought
	perception = StreetPerception.new()
	add_child(perception)
	perception.player = get_tree().get_first_node_in_group("player") as FirstPersonPlayer
	perception.environment_at = environment_at
	perception.set_thought(thought)
	condition.skill = 0.20
	for stage: int in [1, 5, 7, 9, 10, 11]:
		if TlaProgress.is_completed(stage):
			condition.skill += 0.10
	if perception.player != null:
		perception.player.condition = condition
	TlaEvents.impact_hit.connect(_on_impact)

func finish_geometry() -> void:
	for n in get_tree().get_nodes_in_group("reveal_targets"):
		if is_ancestor_of(n):
			var target := n as RevealTarget
			target.use_street_palette(target.get_parent() is CrowdWalker or target.get_parent() is SilentVehicle)

func environment_at(_at: Vector3) -> Vector2:
	return Vector2(0.2, 0.4)

func tactile_location(_at: Vector3) -> Vector3:
	return Vector3.INF

func update_life(_delta: float) -> void:
	pass

func information() -> String:
	return task

# 开发者视图用：当前按 E 会选中哪个交互点。
#
# "按了 E 却没反应""选中了旁边那块牌子"——这类问题最难查，
# 因为玩家看不见选择过程。面板上直接把选中项和它的距离、可及范围写出来。
func debug_selection() -> Dictionary:
	if _selected.is_empty() or perception == null or not is_instance_valid(perception.player):
		return {}
	var object := _selected["object"] as Node3D
	if not is_instance_valid(object):
		return {}
	var at := object.global_position + Vector3(_selected["offset"])
	return {
		"hint": String(_selected["hint"]),
		"name": String(object.name),
		"distance": at.distance_to(perception.player.head_camera.global_position),
		"reach": float(_selected["reach"]),
	}

func thought_text() -> String:
	return _thought_note

func update_touch(_player: FirstPersonPlayer) -> void:
	pass

func register_landmark(body: StaticBody3D, id: StringName, feature: String, area: String) -> void:
	_landmarks[body.get_instance_id()] = {"id": id, "type": &"fixed_edge", "feature": feature, "area": area}

func wall(tag: String, x: float, z: float, length: float, width: float, mat: StringName = &"concrete") -> StaticBody3D:
	return _add_structure(tag, Vector3(x, 1.55, z), Vector3(length, 3.1, width), mat)

func floor_patch(tag: String, x: float, z: float, length: float, width: float, mat: StringName) -> void:
	_add_structure(tag, Vector3(x, -0.13, z), Vector3(length, 0.26, width), mat)

func counter(tag: String, x: float, z: float, mat: StringName = &"wood") -> StaticBody3D:
	return _add_structure(tag, Vector3(x, 0.51, z), Vector3(1.30, 1.02, 0.65), mat)

func interaction(node: Node3D, offset: Vector3, hint: String, response: Callable, reach: float = REACH, auxiliary: bool = true) -> void:
	_points.append({"object": node, "offset": offset, "hint": hint, "use": response, "reach": reach,
		"glow": auxiliary and node is StaticBody3D})

func sign_at(tag: String, at: Vector3, hint: String, response: Callable) -> TouchPlate:
	var plate := TouchPlate.new()
	plate.name = tag
	plate.position = at
	plate.managed_interaction = true
	plate.setup("")
	add_child(plate)
	interaction(plate, Vector3.ZERO, hint, func() -> void:
		TlaEvents.touch_read_started.emit()
		condition.confirm(0.9, true)
		response.call())
	return plate

func walker_at(role: StringName, a: Vector3, b: Vector3, speed: float, phase: float, response: Callable,
		escort_offer: String = "") -> CrowdWalker:
	var walker := CrowdWalker.new()
	walker.setup(a, b, speed, phase)
	walker.street = perception
	walker.push_strength = 0.0
	walker.set_meta("role", role)
	add_child(walker)
	if escort_offer.is_empty():
		interaction(walker, Vector3(0, 1.25, 0), "问路", response, 2.2)
	else:
		interaction(walker, Vector3(0, 1.25, 0), "问路", _talk_to_guide.bind(walker, response, escort_offer), 2.2)
		walker.escort_ended.connect(_on_escort_ended)
	return walker

func _talk_to_guide(walker: CrowdWalker, response: Callable, offer_line: String) -> void:
	if walker.is_escorting():
		walker.end_escort(&"declined")
		return
	if _guide_offer == walker and Time.get_ticks_msec() <= _offer_until:
		_guide_offer = null
		if walker.begin_escort(perception.player):
			answer("那就听着我的脚步走。想自己走了，朝我按 E，或者直接离开。", 4.0)
		else:
			answer("已经走到这排店的末尾啦，你可以继续往前。")
		return
	response.call()
	_guide_offer = walker
	_offer_until = Time.get_ticks_msec() + 10000
	answer(offer_line, 6.0)

func _on_escort_ended(reason: StringName) -> void:
	match reason:
		&"arrived":
			answer("我就走到这儿。沿着这条路继续往前，就能摸到路口按钮。")
		&"blocked":
			answer("前边暂时过不去了。我们先停在这里。")
		&"declined":
			answer("好，那你慢慢走。")
		_:
			answer("先各走各的，留意前边的路。")

func cue(at: Vector3, stream: AudioStream = MARKER_CHIME, db: float = -17.0) -> void:
	if DisplayServer.get_name() == "headless" or stream == null:
		return
	AudioBus.build()
	var sound := AudioStreamPlayer3D.new()
	sound.stream = stream
	sound.bus = AudioBus.BUS_WORLD
	sound.volume_db = db
	sound.unit_size = 5.0
	sound.max_distance = 19.0
	add_child(sound)
	sound.global_position = at
	sound.finished.connect(sound.queue_free)
	sound.play()

func answer(text: String, duration: float = 3.2) -> void:
	TlaEvents.story_line.emit(text, duration)

func finish_task(line: String) -> void:
	if completed:
		return
	completed = true
	answer(line, 3.8)
	TlaEvents.level_completed.emit(level_id, &"door")

func _physics_process(delta: float) -> void:
	if perception == null or completed or not is_instance_valid(perception.player):
		return
	update_life(delta)
	if not perception.input_available():
		perception.set_prompt("")
		return
	var player := perception.player
	_trail_clock -= delta
	_tactile(player, delta)
	_find_interaction(player)
	_update_landmark(player)
	update_touch(player)
	if condition.tension > 0.68:
		perception.set_thought("慢一点。先摸到一个熟悉的东西。")
	elif condition.fatigue > 0.63:
		perception.set_thought("喘口气。慢慢走也能到。")
	else:
		perception.set_thought(thought_text())

func _find_interaction(player: FirstPersonPlayer) -> void:
	var camera := player.head_camera
	var eye := camera.global_position
	var forward := -camera.global_basis.z
	_selected = {}
	var best := -INF
	for point in _points:
		var object := point["object"] as Node3D
		if not is_instance_valid(object):
			continue
		var at := object.global_position + Vector3(point["offset"])
		var relative := at - eye
		var distance := relative.length()
		var facing := relative.normalized().dot(forward)
		var near := distance <= float(point["reach"])
		var accessible := near and perception.can_reach(eye, at, object as CollisionObject3D)
		if point["glow"]:
			var reveal := object.get_node_or_null("RevealTarget") as RevealTarget
			if reveal != null:
				reveal.nearby_strength = 0.13 if accessible and not TlaProgress.realism else 0.0
		var score := facing * 2.0 - distance * 0.4
		if accessible and facing > 0.50 and score > best:
			_selected = point
			best = score
	var hint := "" if _selected.is_empty() else String(_selected["hint"])
	var walker := _selected.get("object") as CrowdWalker
	if walker != null and walker.is_escorting():
		hint = "结束陪同"
	elif walker != null and _guide_offer == walker and Time.get_ticks_msec() <= _offer_until:
		hint = "接受陪同"
	if rest_exit.is_valid():
		hint = "起身"
	perception.set_prompt("" if hint.is_empty() else "E  " + hint)

func _update_landmark(player: FirstPersonPlayer) -> void:
	var body := player.active_touch.contact_body
	if not Input.is_action_pressed("trail") or not is_instance_valid(body) \
			or not _landmarks.has(body.get_instance_id()):
		_touching_landmark = &""
		return
	var landmark: Dictionary = _landmarks[body.get_instance_id()]
	var id := StringName(landmark["id"])
	if _touching_landmark == id:
		return
	_touching_landmark = id
	_last_landmark = id
	var already_known := _remembered.has(id)
	var memory := landmark.duplicate()
	memory["source"] = "触摸"
	memory["temporary"] = body.get_meta("temporary_landmark", false)
	memory["at"] = player.active_touch.contact_point
	memory["fact"] = body.get_meta("orientation_fact", &"")
	memory["confirmed_msec"] = Time.get_ticks_msec()
	memory["reliability"] = condition.reliability()
	_remembered[id] = memory
	var note := "摸到了。记住这里，回来时能认出来。"
	if already_known:
		note = "摸到了记住的%s。" % String(memory["feature"])
	TlaEvents.tactile_feedback.emit(note)

func _tactile(player: FirstPersonPlayer, _delta: float) -> void:
	var p := player.global_position
	var at := tactile_location(p)
	if at != Vector3.INF:
		condition.confirm(0.85, true)
		if _trail_clock <= 0.0 and at.distance_to(_last_mark) >= FOOT_SHADOW_STEP:
			_last_mark = at
			_trail_clock = 0.22
			perception.tactile_at(at)

func _unhandled_input(event: InputEvent) -> void:
	if perception == null or completed or not perception.input_available():
		return
	if event.is_action_pressed("recall"):
		var text := information()
		if _remembered.has(_last_landmark):
			var memory: Dictionary = _remembered[_last_landmark]
			var old := Time.get_ticks_msec() - int(memory.confirmed_msec) > 45000
			if memory.temporary and old:
				text += "\n上次摸到的%s可能已变，得再确认。" % memory.feature
			else:
				text += "\n还记得%s的%s。" % [memory.area, memory.feature]
		answer(text, 4.6)
	elif event.is_action_pressed("place"):
		if rest_exit.is_valid():
			rest_exit.call()
		elif not _selected.is_empty() and is_instance_valid(_selected["object"]):
			var use: Callable = _selected["use"]
			use.call()
		else:
			return
	else:
		return
	get_viewport().set_input_as_handled()

func _on_impact(_kind: String, severity: float) -> void:
	if severity >= 0.60 and perception != null and is_instance_valid(perception.player):
		perception.interrupt(perception.player.global_position)
