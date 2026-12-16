extends StructureBuilder
class_name Level25Builder

const DOOR_X: Array[float] = [6.0, 14.0, 22.0, 30.0, 38.0]
const WIDTH := 3.2
const WALL_Z := 5.0
const TARGET := "社区卫生服务中心"
const STORES: Array[String] = ["便利店", "药店", "裁缝店", "理发店", TARGET]
const READ_RANGE := 1.65
const ASK_RANGE := 2.0
const TACTILE_Z := 3.25

var layout_seed := 1
var shops: Array[String] = []
var target_slot := -1
var confirmed := false
var perception: StreetPerception
var _read_slots: Dictionary = {}
var _plates: Array[TouchPlate] = []
var _door_edges: Array[Array] = []
var _people: Array[CrowdWalker] = []
var _prompt_target: Node3D
var _bump_played := false
var _help_ttl := 0.0
var _trace_timer := 0.0
var _last_trace := Vector3(-100.0, 0.0, 0.0)

static func make_layout(layout_value: int) -> Array[String]:
	var rng := RandomNumberGenerator.new()
	rng.seed = layout_value
	var result: Array[String] = STORES.duplicate()
	for i in range(result.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var item := result[i]
		result[i] = result[j]
		result[j] = item
	return result

func build() -> void:
	shops = make_layout(layout_seed)
	target_slot = shops.find(TARGET)
	perception = StreetPerception.new()
	add_child(perception)
	perception.player = get_tree().get_first_node_in_group("player") as FirstPersonPlayer

	var sidewalk := _add_structure("S25-FLOOR", Vector3(21.5, -0.12, 0), Vector3(49, 0.24, 10), &"wood")
	sidewalk.set_meta("tactile_point_check", _on_tactile_paving)
	_add_structure("S25-WALL-S", Vector3(21.5, 1.6, -5.1), Vector3(49, 3.2, 0.2), &"wood")
	_add_structure("S25-WALL-W", Vector3(-3.1, 1.6, 0), Vector3(0.2, 3.2, 10.4), &"wood")
	_add_structure("S25-WALL-E", Vector3(46.1, 1.6, 0), Vector3(0.2, 3.2, 10.4), &"wood")

	var start := -3.0
	for i in range(DOOR_X.size()):
		var x := DOOR_X[i]
		_add_wall_slice("S25-WALL-N%d" % i, start, x - WIDTH * 0.5)
		start = x + WIDTH * 0.5
		_build_doorway(i, x)
		var plate := TouchPlate.new()
		plate.name = "S25-PLATE-%d" % i
		plate.managed_interaction = true
		plate.setup(shops[i])
		plate.position = Vector3(x + WIDTH * 0.5 + 0.12, 1.28, WALL_Z - 0.30)
		plate.rotation_degrees.y = -90.0
		add_child(plate)
		_plates.append(plate)
		_add_door_trigger(i, x)
	_add_wall_slice("S25-WALL-N5", start, 46.0)

	var exit := LevelExit.new()
	exit.name = "S25-EXIT"
	exit.show_marker = false
	exit.setup(10, &"door", "找到门了。")
	exit.position = Vector3(DOOR_X[target_slot], 0, WALL_Z + 1.25)
	exit.entry_allowed = func() -> bool: return confirmed
	add_child(exit)

	_add_person(&"passerby", Vector3(1, 0, -0.9), Vector3(15, 0, -0.9), 1.05, 0.65)
	_add_person(&"helper", Vector3(8, 0, 1.4), Vector3(19, 0, 1.4), 0.72, 0.18)
	_add_person(&"busy", Vector3(28, 0, -1.9), Vector3(41, 0, -1.9), 1.55, 0.23)

	_build_street_furniture()

	for candidate in get_tree().get_nodes_in_group("reveal_targets"):
		if is_ancestor_of(candidate):
			var reveal := candidate as RevealTarget
			reveal.use_street_palette(reveal.get_parent() is CrowdWalker)

# 街面细节。
#
# 这一关原来只有五个门洞、五块牌子和三个行人，读起来像一条走廊而不是一条街：
# 地面上没有盲道砖（判定是纯数学的 _on_tactile_paving），两侧没有任何街具。
# 这里补上实体盲道和靠南墙一侧的行道树、电线杆、垃圾桶、消防栓。
#
# 位置都压在 z <= -3.3 的南侧：
#   · 读牌子要走到 z≈4.7 的北墙前，射线不能被挡；
#   · 三股人流在 z=-1.9..1.4 之间往返，不能被树池挤住。
func _build_street_furniture() -> void:
	var strip := StreetProps.tactile_strip_lit("S25-BLIND-PATH", 44.0, 22.0)
	add_child(strip)
	strip.position.z = TACTILE_Z
	for x: float in [4.0, 18.0, 32.0, 43.0]:
		var tree := StreetProps.roadside_tree("S25-TREE-%d" % int(x))
		add_child(tree)
		tree.position = Vector3(x, 0.0, -3.9)
	var pole := StreetProps.utility_pole("S25-POLE")
	add_child(pole)
	pole.position = Vector3(11.0, 0.0, -4.2)
	for x: float in [13.5, 27.0]:
		var bin := PropFactory.bin("S25-BIN-%d" % int(x))
		add_child(bin)
		bin.position = Vector3(x, 0.0, -4.3)
	var hydrant := PropFactory.hydrant("S25-HYDRANT")
	add_child(hydrant)
	hydrant.position = Vector3(24.0, 0.0, -4.2)

func _add_wall_slice(node_name: String, start: float, finish: float) -> void:
	_add_structure(node_name, Vector3((start + finish) * 0.5, 1.6, WALL_Z + 0.05),
		Vector3(finish - start, 3.2, 0.2), &"wood")

func _build_doorway(index: int, x: float) -> void:
	var tag := "S25-D%d" % index
	var frame: Array[RevealTarget] = []
	for side: float in [-1.0, 1.0]:
		var post := _add_structure(tag + ("-L" if side < 0 else "-R"),
			Vector3(x + side * WIDTH * 0.5, 1.6, WALL_Z + 0.05), Vector3(0.26, 3.2, 0.26), &"metal")
		frame.append(post.get_node("RevealTarget") as RevealTarget)
		_add_structure(tag + ("-SIDE-L" if side < 0 else "-SIDE-R"),
			Vector3(x + side * WIDTH * 0.5, 1.6, WALL_Z + 1.05), Vector3(0.2, 3.2, 2.1), &"wood")
	var beam := _add_structure(tag + "-TOP", Vector3(x, 2.95, WALL_Z + 0.05),
		Vector3(WIDTH, 0.5, 0.26), &"metal")
	frame.append(beam.get_node("RevealTarget") as RevealTarget)
	_door_edges.append(frame)
	_add_structure(tag + "-FLOOR", Vector3(x, -0.12, WALL_Z + 1.05), Vector3(WIDTH, 0.24, 2.1), &"wood")
	_add_structure(tag + "-BACK", Vector3(x, 1.6, WALL_Z + 2.14), Vector3(WIDTH, 3.2, 0.2), &"wood")

func _add_door_trigger(index: int, x: float) -> void:
	var area := Area3D.new()
	area.position = Vector3(x, 0.95, WALL_Z + 0.9)
	area.collision_layer = 0
	area.collision_mask = 1
	area.monitorable = false
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.7, 1.9, 0.72)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	area.add_child(cs)
	area.body_entered.connect(func(body: Node3D) -> void:
		if body == perception.player:
			visit_door(index)
	)
	add_child(area)

func _add_person(role: StringName, start: Vector3, finish: Vector3, speed: float, phase: float) -> void:
	var walker := CrowdWalker.new()
	walker.setup(start, finish, speed, phase)
	walker.street = perception
	walker.push_strength = 0.0
	walker.set_meta("street_role", role)
	add_child(walker)
	_people.append(walker)

func read_plate(slot: int) -> void:
	if slot < 0 or slot >= _plates.size():
		return
	var plate := _plates[slot]
	plate._read_plate()
	_read_slots[slot] = true
	if slot == target_slot:
		confirmed = true
		perception.set_thought("是这里。门就在牌子旁边。")
	TlaEvents.story_line.emit(plate.read_text, 2.6)

func visit_door(slot: int) -> void:
	if not _read_slots.has(slot) or (slot == target_slot and not confirmed):
		TlaEvents.story_line.emit("先摸一下门旁的牌子。", 1.8)
	elif slot != target_slot:
		if TlaProgress.realism:
			confirmed = false
			perception.set_thought("走错了。再摸一次要去的门牌。")
		TlaEvents.story_line.emit("这不是我要找的地方。", 1.8)

func direction_hint() -> String:
	return "沿着这排店走。从街口数，第%d个门就是。" % (target_slot + 1)

func _physics_process(delta: float) -> void:
	if perception == null or not perception.input_available():
		if perception != null:
			perception.set_prompt("")
		return
	var player := perception.player
	var p := player.global_position
	var eye := player.head_camera.global_position
	_trace_timer -= delta
	_help_ttl = maxf(_help_ttl - delta, 0.0)
	if _on_tactile_paving(p) and _trace_timer <= 0.0:
		var foot := Vector3(snappedf(p.x, 0.25), 0.035, TACTILE_Z)
		if _last_trace.distance_to(foot) > 0.22:
			_last_trace = foot
			_trace_timer = 0.20
			perception.tactile_at(foot)
	if not _bump_played and p.x >= 22.0 and p.x <= 29.0:
		var source := Vector3(26.0, 0.25, -1.4)
		if perception.interrupt(source):
			_bump_played = true
			perception.play_collision(source)
	_prompt_target = _pick_interaction(eye)
	var hint := ""
	if _prompt_target is TouchPlate:
		hint = "E  摸读"
	elif _prompt_target is CrowdWalker:
		hint = "E  问路"
	perception.set_prompt(hint)
	for i in range(_door_edges.size()):
		for edge: RevealTarget in _door_edges[i]:
			edge.nearby_strength = _door_highlight(edge, eye, p)

func _on_tactile_paving(point: Vector3) -> bool:
	return absf(point.z - TACTILE_Z) < 0.46 and point.x > 0.0 and point.x < 44.0

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("place") or perception == null or not perception.input_available() \
		or not is_instance_valid(_prompt_target):
		return
	get_viewport().set_input_as_handled()
	if _prompt_target is TouchPlate:
		read_plate(_plates.find(_prompt_target))
	elif _help_ttl <= 0.0:
		_help_ttl = 2.3
		match _prompt_target.get_meta("street_role"):
			&"helper":
				TlaEvents.story_line.emit(direction_hint(), 3.8)
			&"busy":
				TlaEvents.story_line.emit("不好意思，我赶时间。", 2.0)
			_:
				TlaEvents.story_line.emit("抱歉，这一带我不太熟。", 2.0)

func _door_highlight(edge: RevealTarget, eye: Vector3, p: Vector3) -> float:
	if TlaProgress.realism or p.z > WALL_Z + 0.2:
		return 0.0
	var at := edge.global_position
	if Vector2(p.x - at.x, p.z - at.z).length() > 2.20:
		return 0.0
	return 0.105 if perception.can_reach(eye, at, edge.get_parent() as CollisionObject3D) else 0.0

func _pick_interaction(eye: Vector3) -> Node3D:
	var aim := -perception.player.head_camera.global_basis.z
	var best: Node3D
	var score := -INF
	var choices: Array[Node3D] = []
	choices.append_array(_plates)
	choices.append_array(_people)
	for candidate in choices:
		var at := candidate.global_position
		if candidate is CrowdWalker:
			at.y += 1.35
		var offset := at - eye
		var distance := offset.length()
		var is_plate := candidate is TouchPlate
		if distance > (READ_RANGE if is_plate else ASK_RANGE) or (is_plate and eye.z >= WALL_Z):
			continue
		var facing := aim.dot(offset.normalized())
		if facing < 0.55 or not perception.can_reach(eye, at, candidate as CollisionObject3D):
			continue
		var rank := facing * 2.0 - distance * 0.35
		if rank > score:
			score = rank
			best = candidate
	return best
