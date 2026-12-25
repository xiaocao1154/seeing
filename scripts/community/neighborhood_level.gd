extends LifeLevel
class_name NeighborhoodLevel

const INTRO := {
	"clinic": "要去健康中心。资料在右前方，朝它按 E。按 F 回想下一步。",
	"shopping": "今晚和姐姐做汤。去市场照单买菜，带回家。G 换清单，右键打开。",
	"saturday": "姐姐说她洗碗。我要买菜、办登记，再回家。右前方是资料袋，按 F 回想。",
	"delivery": "把饭盒送到东口扶栏旁。老周说，他会敲两下木架。",
	"sunday": "顺着凸条进物业厅，七楼婆婆给我留了座。",
}
const SundayMeal := preload("res://scripts/community/sunday_meal.gd")
const Layout := preload("res://scripts/community/neighborhood_layout.gd")
const Seat := preload("res://scripts/props/rest_seat.gd")
const Sound := preload("res://scripts/audio/neighborhood_audio.gd")
const Orientation := preload("res://scripts/player/reorientation.gd")
const WALK_SIGNAL := preload("res://assets/audio/chime.wav")

const BUILDING_WALL_HEIGHT := 2.9
const WALL_THICKNESS := 0.24
const WAIT_BEFORE_WALK := 0.75
const WALK_WINDOW := 13.0

var layout := Layout.new()
var points: Dictionary = {}
var _crossings: Dictionary = {}
var _vehicles: Array[SilentVehicle] = []
var _plan_marks: MeshInstance3D
var _safe_position := Vector3.ZERO
var _incident_left := 0.0
var _took_document := false
var _document_prompt := {}
var _confirmed_sign := false
var _buying := false
var _basket_offered := false
var _basket_prompt := {}
var _reserved := false
var _bench_sound_left := 0.0
var _has_groceries := false
var _push_spent := false
var _has_parcel := false
var _passage_entry := ""
var _last_landing := ""
var _ping_left := 0.0
var _crossed_passage := false
var _last_passage_plate := &""
var _delivered_parcel := false
var _market_texture_shown := false
var _checkout_item: LifeItem
var _checklist: BrailleChecklist
var _was_interrupted := false
var _sound: NeighborhoodAudio
var _orientation: Reorientation
var _left_home := false
var _works_seen := false
var _notice_read := false
var _rack_beats := 0
var _beat_left := 0.0
var _rail_recognized := false
var _time_warned := false
var _offered_reschedule := false
var appointment_outcome: StringName = &""
var errand := ""
var _wrong_goods := false
var _warned_awning := false
var _market_care_stage: StringName = &""
var _market_aid_point: TouchPlate
var _market_aid_offered := false
var _asked := {}
var _directions := {}
var _trip_meters := 0.0
var _last_step := Vector3.ZERO
var _meal: SundayMeal

func _init(id := 14) -> void:
	level_id = id

func build() -> void:
	if not layout.load_data(level_id):
		push_error("社区地图加载失败")
		return
	errand = layout.day.task
	start_life(level_id, TlaProgress.level_title(level_id), INTRO[errand])
	if level_id == 16:
		_thought_note = "物业北巷施工。去健康中心登记前，先按 E 拿右前方的资料。"
	perception.set_thought(_thought_note, true)
	start = Layout.point(layout.data["spawn"], 0.08)
	_last_step = start
	if is_instance_valid(perception.player):
		perception.player.guard_enabled = true
		if _needs_food():
			perception.player.market_accident.connect(_on_market_accident)
	_safe_position = start
	_build_ground()
	for building: Dictionary in layout.data["buildings"]:
		_build_building(building)
	for landmark: Dictionary in layout.data["landmarks"]:
		_build_landmark(landmark)
	_build_roadworks()
	for row: Dictionary in layout.data.get("upper_obstacles", []):
		var extent: Array = row.size
		var material_id := StringName(row.get("material", "metal"))
		var obstacle := _add_structure(row.label, Layout.point(row.position, row.height),
			Vector3(extent[0], extent[1], extent[2]), material_id)
		obstacle.set_meta("upper_hazard", row.label)
		if row.has("sprint_impact_zone"):
			obstacle.set_meta("sprint_impact_zone", StringName(row.sprint_impact_zone))
		if row.has("support"):
			var underside := float(row.height) - float(extent[1]) * 0.5
			_add_structure("木架侧脚", Layout.point(row.support, underside * 0.5),
				Vector3(0.22, underside, 0.40), material_id)
	for prop: Dictionary in layout.data.get("props", []):
		_build_prop(prop)
	for row: Dictionary in layout.data["points"]:
		points[String(row["id"])] = row
	_build_plan_marks()
	_build_task()
	_build_traffic()
	_build_people()
	_sound = Sound.new()
	add_child(_sound)
	_sound.setup(perception, layout.data["audio_zones"])
	if _needs_food():
		_sound.place_produce_crates(Layout.point(points["market_stall"]["position"], 1.1))
	_orientation = Orientation.new()
	add_child(_orientation)
	_orientation.setup(perception, _remembered_landmark)
	finish_geometry()

func _build_ground() -> void:
	var bounds := Layout.rectangle(layout.data["bounds"])
	_split_ground("社区地面", bounds, -0.03)
	for road: Dictionary in layout.data["roads"]:
		_split_ground(String(road["id"]), Layout.rectangle(road["rect"]), 0.0)
	_build_underpass()
	var edges := [
		Vector4(bounds.get_center().x, bounds.position.y, bounds.size.x, 0.35),
		Vector4(bounds.get_center().x, bounds.end.y, bounds.size.x, 0.35),
		Vector4(bounds.position.x, bounds.get_center().y, 0.35, bounds.size.y),
		Vector4(bounds.end.x, bounds.get_center().y, 0.35, bounds.size.y),
	]
	for i in range(edges.size()):
		var edge: Vector4 = edges[i]
		_add_structure("社区边界 %d" % (i + 1), Vector3(edge.x, 1.4, edge.y), Vector3(edge.z, 2.8, edge.w), &"concrete")

# 给连续的下坡、平段和上坡留出真实空间，地面和道路不能从上方封住坡口。
func _split_ground(tag: String, rect: Rect2, y: float) -> void:
	var gap := rect.intersection(layout.passage)
	if not gap.has_area():
		_lay_ground(tag, rect, y, &"concrete")
		return
	for r in [Rect2(rect.position.x, rect.position.y, gap.position.x - rect.position.x, rect.size.y),
			Rect2(gap.end.x, rect.position.y, rect.end.x - gap.end.x, rect.size.y),
			Rect2(gap.position.x, rect.position.y, gap.size.x, gap.position.y - rect.position.y),
			Rect2(gap.position.x, gap.end.y, gap.size.x, rect.end.y - gap.end.y)]:
		if r.has_area():
			_lay_ground(tag, r, y, &"concrete")

func _build_underpass() -> void:
	var cfg: Dictionary = layout.data.underpass
	var gap := layout.passage
	var x := gap.get_center().x
	var z := gap.get_center().y
	var w := gap.size.x
	var low := -0.03 - float(cfg.drop)
	var north := float(cfg.covered[0])
	var south := float(cfg.covered[1])
	var high := float(cfg.deck_y)
	var span := Layout.rectangle(layout.data.bounds)
	var mid := span.get_center().x
	_add_structure("高架梁", Vector3(mid, high, z), Vector3(span.size.x, 0.68, 8), &"concrete")
	for offset in [-3.9, 3.9]:
		_add_structure("高架护墙", Vector3(mid, high + 0.8, z + offset), Vector3(span.size.x, 1, 0.2), &"metal")
	for pier in cfg.piers:
		_add_structure("桥墩", Vector3(pier, high * 0.5, z), Vector3(1.2, high, 1.1), &"concrete")
		_add_structure("桥墩盖梁", Vector3(pier, high - 0.65, z), Vector3(1.5, 0.65, 6.4), &"concrete")
	_add_structure("地道顶板", Vector3(x, 2.42, z), Vector3(w, 0.38, south - north), &"concrete")
	# 扶手随坡转动。三段接头在同一高度，不在坡脚添加容易绊脚的门槛。
	var ends := [Vector2(gap.position.y, -0.03), Vector2(north, low), Vector2(south, low), Vector2(gap.end.y, -0.03)]
	for i in 3:
		var a: Vector2 = ends[i]
		var b: Vector2 = ends[i + 1]
		var center := a.lerp(b, 0.5)
		var tilt := -a.angle_to_point(b)
		var length := a.distance_to(b)
		var floor_body := _add_structure("地道防滑板" if i == 1 else "地道缓坡",
			Vector3(x, center.y - 0.12, center.x), Vector3(w, 0.24, length + 0.012),
			&"metal" if i == 1 else &"concrete")
		floor_body.rotation.x = tilt
		for side in [-1, 1]:
			var edge: float = x + side * (w * 0.5 - 0.1)
			var height := 3.68 if i == 1 else 1.45
			var wall := _add_structure("地道侧壁", Vector3(edge, center.y + height * 0.5 - 0.13, center.x),
				Vector3(0.2, height, length), &"concrete")
			wall.rotation.x = tilt
			var rail := _add_structure("桥下连续扶手", Vector3(edge - side * 0.16, center.y + 0.97, center.x),
				Vector3(0.11, 0.12, length), &"metal")
			rail.rotation.x = tilt
			register_landmark(rail, &"passage_rail", "地道的金属扶手", "桥下")
			register_landmark(wall, &"passage_side", "扶手下的水泥矮墙", "桥下")

func _lay_ground(tag: String, rect: Rect2, height: float, material_id: StringName) -> StaticBody3D:
	var center := rect.get_center()
	var ground := _add_structure(tag, Vector3(center.x, height - 0.14, center.y),
		Vector3(rect.size.x, 0.28, rect.size.y), material_id)
	ground.set_meta("tactile_point_check", layout.is_tactile)
	return ground

func _build_building(row: Dictionary) -> void:
	var name := String(row["label"])
	var rect := Layout.rectangle(row["rect"])
	var center := rect.get_center()
	var material_id := StringName(row.get("material", "concrete"))
	if not row.get("interior", false):
		_add_structure(name, Vector3(center.x, 2.0, center.y), Vector3(rect.size.x, 4, rect.size.y), material_id)
		return
	_lay_ground(name + "室内地面", rect, 0.025, &"concrete")
	for side: String in ["n", "s", "w", "e"]:
		_wall_with_gaps(name, rect, side, row, material_id)
	_add_structure(name + "屋顶", Vector3(center.x, BUILDING_WALL_HEIGHT + 0.14, center.y),
		Vector3(rect.size.x, 0.28, rect.size.y), material_id)

func _wall_with_gaps(tag: String, rect: Rect2, side: String, building: Dictionary, material_id: StringName) -> void:
	var across_x := side == "n" or side == "s"
	var edge := rect.position.y if side == "n" else rect.end.y
	if not across_x:
		edge = rect.position.x if side == "w" else rect.end.x
	var start_at := rect.position.x if across_x else rect.position.y
	var end_at := rect.end.x if across_x else rect.end.y
	var doors: Array = building.get("doors", [])
	if doors.is_empty() and building.has("door"):
		doors = [building["door"]]
	var cuts: Array[Vector2] = []
	for opening: Dictionary in doors:
		if opening.get("side", "") != side:
			continue
		var middle := float(opening["center"])
		var half := float(opening["width"]) * 0.5
		cuts.append(Vector2(middle - half, middle + half))
		_wall_segment(tag + "门眉", across_x, edge, middle - half, middle + half, material_id, 2.28)
	cuts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	for cut in cuts:
		_wall_segment(tag, across_x, edge, start_at, cut.x, material_id)
		start_at = cut.y
	_wall_segment(tag, across_x, edge, start_at, end_at, material_id)

func _wall_segment(tag: String, across_x: bool, edge: float, a: float, b: float,
		material_id: StringName, base := 0.0) -> void:
	if b - a < 0.05:
		return
	var middle := (a + b) * 0.5
	var h := BUILDING_WALL_HEIGHT - base
	var y := base + h * 0.5
	var at := Vector3(middle, y, edge) if across_x else Vector3(edge, y, middle)
	var size := Vector3(b - a, h, WALL_THICKNESS) if across_x else Vector3(WALL_THICKNESS, h, b - a)
	_add_structure(tag, at, size, material_id)

func _build_landmark(row: Dictionary) -> void:
	var extent: Array = row["size"]
	var size := Vector3(extent[0], extent[1], extent[2])
	var body := _add_structure(row["label"], Layout.point(row["position"], size.y * 0.5), size,
		StringName(row["material"]))
	register_landmark(body, StringName(row["id"]), row["label"], _region_name(body.global_position))
	if _needs_food() and row.has("sprint_impact_zone"):
		body.set_meta("sprint_impact_zone", StringName(row.sprint_impact_zone))
	if row.get("seat", false):
		var seat := Seat.new()
		add_child(seat)
		seat.setup(self, body)

func _build_roadworks() -> void:
	var works: Dictionary = layout.data["roadworks"]
	for edge: Array in works["channel_edges"]:
		_build_alley_rail("窄巷边栏", edge, 0.93)
	if not layout.day.works:
		return
	var barrier := _build_alley_rail("施工封栏", works["barrier_rect"], 1.25)
	register_landmark(barrier, &"roadworks", "施工封栏", "物业北侧窄巷")
	barrier.set_meta("orientation_subject", &"roadworks")
	barrier.set_meta("orientation_fact", &"blocked")
	barrier.set_meta("orientation_hint", "施工封栏")
	barrier.set_meta("temporary_landmark", true)

func _build_alley_rail(title: String, bounds: Array, height: float) -> StaticBody3D:
	var rect := Layout.rectangle(bounds)
	var center := rect.get_center()
	return _add_structure(title, Vector3(center.x, height * 0.5, center.y),
		Vector3(rect.size.x, height, rect.size.y), &"metal")

func _build_prop(row: Dictionary) -> void:
	var node: Node3D
	var name := String(row["id"])
	match row["kind"]:
		"tree":
			node = StreetProps.roadside_tree(name)
		"bin":
			node = PropFactory.bin(name)
		"bike":
			node = StreetProps.shared_bike_pile(name, 1)
		"stall":
			node = StreetProps.street_stall(name)
		"fence", "barrier":
			var long_side := 2.2 if row["kind"] == "fence" else 1.3
			var high := 0.98 if row["kind"] == "fence" else 0.34
			_add_structure(name, Layout.point(row["position"], high * 0.5), Vector3(long_side, high, 0.25),
				&"metal", float(row.get("yaw", 0.0)))
			return
		_:
			return
	add_child(node)
	node.position = Layout.point(row["position"], 0.04)
	node.rotation_degrees.y = float(row.get("yaw", 0.0))

func _build_plan_marks() -> void:
	var lines := PackedVector3Array()
	for path: Dictionary in layout.data["tactile_paths"]:
		var vertices: Array = path["points"]
		for i in range(vertices.size() - 1):
			lines.append(Layout.point(vertices[i], 0.09))
			lines.append(Layout.point(vertices[i + 1], 0.09))
	_plan_marks = MeshInstance3D.new()
	_plan_marks.name = "社区盲道辅助线"
	EdgeMeshFactory.apply_mesh(_plan_marks, EdgeMeshFactory.segments(lines))
	_plan_marks.material_override = EdgeMeshFactory.line_material(Color("#edebd2"))
	_plan_marks.hide()
	add_child(_plan_marks)

func set_developer_marks(visible: bool) -> void:
	if is_instance_valid(_plan_marks):
		_plan_marks.visible = visible

func _region_name(at: Vector3) -> String:
	return String(layout.region_at(at).get("label", "社区"))

func environment_at(at: Vector3) -> Vector2:
	var region := layout.region_at(at)
	return Vector2(region["noise"], region["familiarity"])

func tactile_location(at: Vector3) -> Vector3:
	return layout.tactile_point(at)

func active_region() -> Dictionary:
	if not is_instance_valid(perception.player):
		return {}
	return layout.region_at(perception.player.global_position)

func _marker(id: String, hint: String, callback: Callable) -> void:
	if not points.has(id):
		return
	var row: Dictionary = points[id]
	var plate := sign_at(row["label"], Layout.point(row["position"], float(row.get("height", 1.22))), hint,
		func() -> void:
			callback.call()
			if _directions.get("target", "") == id and not _directions.verified:
				_directions.verified = true
				_directions.source = row.label
				_directions.confirmed_msec = Time.get_ticks_msec()
				TlaEvents.tactile_feedback.emit("对上了，摸到的是%s。" % row.label))
	if id in ["north_rail", "south_rail", "rail_button"]:
		register_landmark(plate, StringName(id), row.label, "桥下")

func _build_task() -> void:
	_marker("north_rail", "摸读扶手 · 物业侧", _passage_sign.bind("north_rail"))
	_marker("south_rail", "摸读扶手 · 市场侧", _passage_sign.bind("south_rail"))
	_marker("rail_button", "按下凸点 · 听出口", _ring_exit)
	if errand == "sunday":
		_meal = SundayMeal.new()
		add_child(_meal)
		_meal.setup(self, points, TlaProgress.meal_seat)
		_marker("property_sign", "摸读物业门牌", _meal.read_notice)
		return
	if errand == "delivery":
		_marker("lunch_drop", "放好老周的饭盒", _deliver_lunch)
		_marker("works_notice", "摸读施工告示", _read_works_notice)
		return
	if errand != "shopping":
		_marker("home_note", "摸住资料袋", _take_document)
		if points.has("home_note"):
			_document_prompt = _points.back()
	_marker("home_threshold", "摸读楼门 / 回家" if _needs_food() else "摸读楼门出口牌", _doorstep)
	_marker("east_landing", "摸读横道边的凸字牌", func() -> void: answer("已到北横道东侧。健康中心在沿盲道往前、再摸到的第一处宽门。"))
	_marker("works_notice", "摸读施工告示", _read_works_notice)
	_marker("clinic_sign", "摸读健康中心门牌", _read_center_sign)
	if errand != "shopping":
		_marker("clinic_desk", "交资料 / 办登记", _visit_desk)
	_marker("alternate_goods", "摸摸干货 / 选购", _dry_goods)
	_marker("market_sign", "摸读集市入口", _market_entrance)
	_marker("market_west_sign", "摸读市场西侧入口牌", func() -> void: answer("市场西门。沿屋里的凸条可走到木扶栏，买菜摊在它的另一头。"))
	_marker("market_outdoor_stall", "摸摸竹筐 / 问摊主", _ask_for_basket)
	if points.has("market_outdoor_stall"):
		_basket_prompt = _points.back()
	_marker("market_stall", "摸商品 / 问价 / 接货", _buy_groceries)
	_marker("market_pickup", "暂放 / 取回购物袋", _move_groceries)
	_marker("shop_sign", "摸读沿街店牌", func() -> void: answer("便民店。去健康中心可沿东边的人行道，前面有公交站。"))
	_marker("shop_side_sign", "摸读杂货店侧门门牌", func() -> void: answer("杂货店侧门。进门沿凸条绕过货架，就能到收银台。"))
	if layout.day.shop == "open":
		_marker("shop_counter", "和店员说话 / 接包裹", _collect_neighbor_parcel)
	_marker("park_sign", "摸读公园牌 / 呼叫长椅声标", _find_park_bench)
	_marker("bus_sign", "摸读站牌", func() -> void: answer("社区公交站。沿这侧盲道往北，过马路可以到公园。"))
	_marker("facility_sign", "摸读公共设施牌", func() -> void: answer("公园公共洗手间。需要坐一会儿，可以去南边步道旁的长椅。"))
	_marker("property_sign", "摸读物业牌 / 递包裹", _drop_neighbor_parcel)
	if points.has("rest_bench"):
		var bench_info: Dictionary = points["rest_bench"]
		var bench := _add_structure(bench_info["label"], Layout.point(bench_info["position"], 0.25),
			Vector3(1.65, 0.50, 0.58), &"wood")
		register_landmark(bench, &"park_bench", bench_info["label"], "社区公园")
		var seat := Seat.new()
		add_child(seat)
		seat.setup(self, bench)
	if is_instance_valid(perception.player):
		_checklist = BrailleChecklist.new()
		perception.player.add_child(_checklist)
		perception.player.checklist = _checklist

# 声源在两天都不挪动。让声音越过封栏，但绝不把它当成通路证明。
func _tick_rack(delta: float, at: Vector2, works: Dictionary) -> void:
	if _rack_beats >= 2 or not perception.input_available():
		return
	if _rack_beats == 0:
		if not Layout.rectangle(works["approach_rect"]).has_point(at):
			return
	else:
		_beat_left -= delta
		if _beat_left > 0.0:
			return
	_rack_beats += 1
	_beat_left = 0.53
	var rack: Dictionary = points["lunch_drop"]
	cue(Layout.point(rack.position, rack.height), preload("res://assets/audio/strike_wood_light_0.wav"), -10.5)

func _deliver_lunch() -> void:
	var ending := "老周：“就隔一条巷子，早知道我去拿。”" if level_id == 18 else "这回，真就隔一条巷子。下回换他送馄饨。"
	finish_task("饭盒放好了。这趟走了约 %d 米。%s" % [roundi(_trip_meters), ending])

func _needs_food() -> bool:
	return errand in ["shopping", "saturday"]

func _doorstep() -> void:
	if not _needs_food():
		answer("从楼门出来，沿凸条走。转角处沿直路到带按钮的缓坡。")
	elif _checkout_item == null:
		answer("沿门外盲道到内院，往南过街就是市场。买好菜再回这块牌子前。")
	elif _checkout_item.place == LifeItem.Place.ON_TABLE:
		answer("袋子还放在市场的暂放台。得回去拿。")
	elif _wrong_goods:
		answer("这袋是干货。拿回市场的鲜菜摊就能换。")
	elif errand == "saturday" and appointment_outcome.is_empty():
		answer("晚饭有着落了。还得去健康中心办登记。" if _took_document else "出门前，还得回屋拿资料袋。")
	else:
		_checkout_item.deliver()
		perception.player.set_shopping_bag(false)
		var care_line := _market_family_line()
		if not care_line.is_empty():
			finish_task(care_line)
		else:
			finish_task("回到家，姐姐接过了菜。她还记得我们说好的，今晚她洗碗。" if errand == "saturday"
				else "钥匙挂回老地方。豆腐切小块，姐姐喜欢多放一点胡椒。")

# 玩家决定是否求助。只有真的摔倒、或第三次撞头才开启这段。
func _on_market_accident(zone: StringName, severe: bool) -> void:
	if completed or not _needs_food():
		return
	if severe and zone == &"head" and _market_care_stage != &"head_check":
		_market_care_stage = &"head_check"
		TlaProgress.record_market_care(level_id, &"head_check", 68)
		answer("这趟先到这里。爸爸：别急着起来，我来接你。检查费记在家里账上。", 4.0)
		if get_parent().has_method("fail_market_route"):
			get_parent().call_deferred("fail_market_route")
		elif is_instance_valid(perception.player):
			perception.player.reset_market_accidents()
	elif zone == &"trip" and _market_care_stage == &"":
		_market_care_stage = &"tripped"
		_add_market_aid.call_deferred()
		TlaEvents.tactile_feedback.emit("可以沿凸条回北门，去门外值班台问人；也可以先把菜带回家。")

func _add_market_aid() -> void:
	if not is_instance_valid(_market_aid_point) and not completed and _market_care_stage == &"tripped":
		_market_aid_point = sign_at("市场北门值班台", Vector3(28.40, 1.10, 72.80),
			"和值班员谈谈", _ask_market_aid)

func _ask_market_aid() -> void:
	if _market_care_stage == &"checked":
		answer("值班员：已经记在家里那张账上了，不用再付。")
		return
	if _market_care_stage != &"tripped":
		return
	if not _market_aid_offered:
		_market_aid_offered = true
		var confirm_hint := "再点「互动」" if TlaInput.touch_enabled() else "再按 E"
		answer("值班员：要联系社区诊所来看看，可以%s。检查费 28 元。想先回家，也不用登记。" % confirm_hint, 5.0)
		return
	_market_care_stage = &"checked"
	TlaProgress.record_market_care(level_id, &"check", 28)
	answer("值班员：诊所来过了。妈妈说你可以按自己的步子走，有事再叫她。", 4.5)

func _market_family_line() -> String:
	if _market_care_stage == &"tripped":
		TlaProgress.record_market_care(level_id, &"home", 0)
	var record := TlaProgress.market_care(level_id)
	match StringName(record.get("outcome", "")):
		&"head_check":
			return "妈妈：菜带回来了。上回的检查费 68 元记好了。下次要我陪到市场，还是你自己走？"
		&"check":
			return "回到家，妈妈接过菜：检查费 28 元记下了。你先歇会儿，锅我来开。"
		&"home":
			return "妈妈接过菜：不用急着说没事。你要我陪你，还是先坐一会儿？"
	return ""

func _find_park_bench() -> void:
	if not points.has("rest_bench"):
		answer("社区公园。健康中心在公园西边。")
		return
	if _bench_sound_left > 0:
		return
	_bench_sound_left = 2.8
	var seat := Layout.point(points["rest_bench"]["position"], 0.80)
	cue(seat, preload("res://assets/audio/strike_metal_light_0.wav"), -10.0)
	answer("社区公园。长椅旁的声标响了。沿着步道走，累了就坐一会儿。健康中心在西边。", 4.8)

func _ask_for_basket() -> void:
	if not _needs_food() or _checkout_item != null:
		answer("摊主：这是空筐。菜在里面卖，走西门人少些。")
	elif _reserved:
		_reserved = false
		_basket_offered = false
		_sound.reserve_crates(false)
		_basket_prompt.hint = "摸摸竹筐 / 问摊主"
		answer("摊主：行，不留菜了。你进去慢慢挑。")
	elif not _basket_offered:
		_basket_offered = true
		_basket_prompt.hint = "约好留菜 / 三下木筐"
		answer("摸到一只空筐。摊主：要我托里面的人留一份汤料吗？再按 E，约好敲三下木筐。", 5.0)
	else:
		_reserved = true
		_sound.reserve_crates(true)
		_basket_prompt.hint = "取消留菜"
		answer("摊主：豆腐和叶菜给你包好。进市场听三下木筐。只管找摊，脚下还得探。", 4.4)

func _market_entrance() -> void:
	if _reserved:
		answer("记得跟摊主约好了，三下木筐是取菜的摊子。东边有棚沿和低筐，先扫探。")
		return
	if not _needs_food():
		answer("菜市场。嘈杂的是主门，贴西侧也能进。")
		return
	var guard_hint := "按住「护身」" if TlaInput.touch_enabled() else "按住 B"
	answer("沿凸条进，听菜摊的木筐响两下。东侧有遮棚、架沿和空筐。%s护身，脚下先扫探。" % guard_hint, 5.0)

func _dry_goods() -> void:
	if _checkout_item != null:
		answer("摊主：你的袋子放在暂放台上了。" if _checkout_item.place == LifeItem.Place.ON_TABLE
			else ("摊主：拿到鲜菜摊就能换。" if _wrong_goods else "摊主：你那袋不用换，做汤正合适。"))
		return
	_checkout_item = LifeItem.new(&"dried", "豆干和笋干", "薄片和一把干笋。")
	_checkout_item.take()
	_wrong_goods = true
	_basket_prompt.hint = "摸摸竹筐 / 问摊主"
	perception.player.set_shopping_bag(true)
	answer("这是豆干和笋干。和清单对不上，鲜菜摊可以帮我换。")

func _take_document() -> void:
	if _took_document:
		var timing := "登记还剩 %d 秒。" % ceili(remaining) if remaining > 0.0 else "过了时段，仍可以到前台改约。"
		if not appointment_outcome.is_empty():
			timing = "登记这件事已经办妥了。"
		answer("资料已经装好。" + timing)
		return
	_took_document = true
	if not _document_prompt.is_empty():
		_document_prompt["hint"] = "核对资料和预约"
	remaining = float(layout.data["appointment"]["seconds"])
	_thought_note = "带好资料了。先找门外的凸条。登记有时间，来不及也能去前台改约。"
	answer("资料袋就在身上。沿脚边的凸条出门，按住 X 能扫到它。")

func _read_works_notice() -> void:
	_notice_read = true
	_notice_roadworks()
	_orientation.record_interaction("施工告示说前面暂时封闭", &"roadworks", 0.95, &"blocked")
	answer("告示：本段窄巷暂时封闭。退回入口扶栏，沿屋外凸条从另一侧绕过去。")

func _notice_roadworks() -> void:
	if _works_seen or not is_instance_valid(_orientation):
		return
	if _orientation.begin_detour():
		_works_seen = true
		if not _notice_read:
			answer("横着一道硬栏。我把饭盒往怀里收了收。" if errand == "delivery"
				else "横着一道硬栏。往前的路呢？", 3.8)

func _read_center_sign() -> void:
	_confirmed_sign = true
	_orientation.record_interaction("社区健康中心门牌", &"clinic_sign")
	if errand == "shopping" or not appointment_outcome.is_empty():
		answer("社区健康中心。今天还要去市场，西侧入口清静些。")
		return
	_thought_note = "是社区健康中心。沿走廊右手边的扶栏去登记台。"
	answer("摸到了，是社区健康中心。转进宽门，沿右手边扶栏往前。")

func _visit_desk() -> void:
	if not appointment_outcome.is_empty():
		answer("前台：已经办好了，资料收好。")
	elif not _took_document:
		answer("前台：办理登记需要资料袋。回家取来后还可以改期。")
	elif not _confirmed_sign:
		answer("先回门口摸一摸门牌，认清下次从哪里进来。")
	elif _offered_reschedule:
		appointment_outcome = &"rescheduled"
		_finish_registration("前台：改到明早了。资料收好，下次还从这个门进。")
	elif remaining <= 0.0:
		_offered_reschedule = true
		_thought_note = "这次时段过了。朝登记台再按 E，就能改到明早。"
		answer("我把资料往前一递，才听见前台叫了下一个号。前台：这次晚了一点，没关系。再按 E，可改到明早。", 4.9)
	else:
		appointment_outcome = &"on_time"
		_finish_registration("前台：资料收到了。下次还从这边进。")

func _finish_registration(line: String) -> void:
	_offered_reschedule = false
	if errand == "saturday":
		_thought_note = _food_goal()
		answer(line + _thought_note)
	else:
		finish_task(line)

func _food_goal() -> String:
	if _reserved and _checkout_item == null:
		return "菜已经留好了。进市场听三下木筐，到摊前按 E 取菜。"
	if _checkout_item == null:
		return "去市场买晚饭的菜。G 换清单，右键打开。"
	if _checkout_item.place == LifeItem.Place.ON_TABLE:
		return "先去市场暂放台取回袋子。"
	if _wrong_goods:
		return "把干货带到鲜菜摊换成清单上的食材。"
	return "带菜回家，在楼门外摸读凸字牌。"

func _buy_groceries() -> void:
	if _checkout_item != null and _checkout_item.place == LifeItem.Place.ON_TABLE:
		answer("袋子在市场暂放台，先拿回来。")
	elif _has_groceries:
		answer("买好的豆腐和叶菜还在袋里。")
	elif _wrong_goods:
		_checkout_item.category = &"groceries"
		_checkout_item.identity = "豆腐和叶菜"
		_checkout_item.texture = "袋里一个方盒，还有一捆带水的菜。"
		_wrong_goods = false
		_has_groceries = true
		answer("摊主：换好了。这个方盒才是嫩豆腐，旁边是叶菜。")
	elif not _buying and not _reserved:
		_buying = true
		answer("摊主：有豆腐和叶菜。想顺路买回家，就再按 E。")
	else:
		_checkout_item = LifeItem.new(&"groceries", "豆腐和叶菜", "袋里一个方盒，还有一捆带水的菜。")
		_checkout_item.take()
		_has_groceries = true
		perception.player.set_shopping_bag(true)
		answer("摊主：三下，你听出来了。留的豆腐和叶菜都在这儿。" if _reserved else "接过豆腐和叶菜。今晚就做汤。")
	if _reserved and _has_groceries:
		_basket_prompt.hint = "摸摸竹筐 / 问摊主"
		_reserved = false
		_sound.reserve_crates(false)

func _move_groceries() -> void:
	if _checkout_item == null:
		answer("这里有个暂放购物袋的台面。")
	elif _checkout_item.place == LifeItem.Place.CARRIED:
		_checkout_item.set_down()
		perception.player.set_shopping_bag(false)
		answer("把%s放在暂放台上了。" % _checkout_item.identity)
	else:
		_checkout_item.take()
		perception.player.set_shopping_bag(true)
		answer("摸到原来的袋口，取回了%s。" % _checkout_item.identity)

func _passage_sign(id: String) -> void:
	var north := id == "north_rail"
	_last_landing = id
	answer(("一道横纹，物业侧。坡外凸条转向物业。" if north else "两道横纹，市场侧。坡外凸条接回市场街。")
		+ "坡上没有盲道。沿金属扶手走，平段有凸点按钮。", 5.5)

func _ring_exit() -> void:
	if _ping_left > 0.0:
		return
	_ping_left = 2.2
	var north := _passage_entry == "south_rail"
	var point: Dictionary = points["north_rail" if north else "south_rail"]
	cue(Layout.point(point.position, 1.1), WALK_SIGNAL, -11.0)
	answer("物业侧出口响了一声。" if north else "市场侧出口响了一声。")

func _tick_passage(at: Vector2, delta: float) -> void:
	_ping_left = maxf(0.0, _ping_left - delta)
	var gap := layout.passage
	var side := "north_rail" if at.y < gap.get_center().y else "south_rail"
	if gap.has_point(at):
		if _passage_entry.is_empty():
			_passage_entry = side
			_last_landing = ""
			var action := "按住摸探" if TlaInput.touch_enabled() else "按住 C"
			answer("凸条在坡口断了。%s贴着扶手走，平地上摸找凸点。" % action, 4.2)
	elif not _passage_entry.is_empty():
		if _passage_entry != side:
			_crossed_passage = true
			answer("脚下又有凸条了。扶手末端有出口铭牌。")
		_passage_entry = ""

func _collect_neighbor_parcel() -> void:
	if _delivered_parcel:
		answer("店员：包裹送到了，多谢。")
	elif _has_parcel:
		answer("店员：过南横道，往市场走。第一次岔口转向地道，第二次岔口才是绕远的盲道。", 5.2)
	else:
		_has_parcel = true
		answer("店员：帮忙捎到物业吧。过南横道可以走桥下，认准一道横纹的出口。也能沿盲道绕过去。", 5.6)

func _drop_neighbor_parcel() -> void:
	if _has_parcel:
		_has_parcel = false
		_delivered_parcel = true
		answer("物业签收了纸袋。我把那道横纹也记住了。" if _crossed_passage and _last_landing == "north_rail" else "物业签收了纸袋。你记住了门口凸板的边角。")
	else:
		answer("这是社区物业。健康中心在街道对面。")

func _remembered_landmark() -> Dictionary:
	return _remembered.get(_last_landmark, {})

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("recall") and is_instance_valid(_orientation) and perception.input_available():
		var memory := _remembered_landmark()
		if not memory.is_empty():
			_orientation.record_recall(memory)
		if not _directions.is_empty():
			var age := Time.get_ticks_msec() - int(_directions.confirmed_msec)
			if age < 45000:
				TlaEvents.tactile_feedback.emit("已摸认：" + _directions.source if _directions.verified
					else "听%s说过，入口还要自己摸认。" % _directions.source)
	super._unhandled_input(event)

func update_touch(player: FirstPersonPlayer) -> void:
	if _touching_landmark != _last_passage_plate:
		_last_passage_plate = _touching_landmark
		var use := "点互动" if TlaInput.touch_enabled() else "按 E"
		match _touching_landmark:
			&"rail_button":
				TlaEvents.tactile_feedback.emit("扶手上有个圆凸点。转向它，%s听出口。" % use)
			&"south_rail", &"north_rail":
				TlaEvents.tactile_feedback.emit("指尖摸到%s。转向它，%s读牌。" % [
					"一道横纹" if _touching_landmark == &"north_rail" else "两道横纹", use])
	if level_id == 19 and not _rail_recognized and _touching_landmark == &"new_lane_rail":
		_rail_recognized = true
		answer("我又把饭盒往怀里收了收。这回，扶手顺着巷子往前。", 3.8)
	if _meal != null:
		_meal.feel(player)
		return
	var stall_label: String = points.get("market_stall", {}).get("label", "")
	var target := _selected.get("object") as Node3D
	var sensing := Input.is_action_pressed("trail") and target != null and target.name == stall_label
	if sensing and not _market_texture_shown and target.global_position.distance_to(player.global_position) < 1.95:
		TlaEvents.tactile_feedback.emit("摸到方方的包装和带水的叶脉。")
	_market_texture_shown = sensing

func information() -> String:
	if _meal != null:
		return _meal.recall()
	var parcel := ""
	if _has_parcel:
		parcel = "\n纸袋送物业。桥下认一道横纹，或沿盲道走西横道。"
		if _last_landing == "north_rail":
			parcel = "\n摸到一道横纹了，找物业门牌交纸袋。"
	if errand == "delivery":
		if _works_seen and Layout.rectangle(layout.data["roadworks"]["approach_rect"]).has_point(
				Vector2(perception.player.global_position.x, perception.player.global_position.z)):
			return INTRO.delivery + "\n退回巷口，沿屋外凸条绕行。也可朝告示按 E 摸读。"
		return INTRO.delivery
	if _market_care_stage == &"tripped":
		parcel += "\n可去市场北门外和值班员谈谈，或回家告诉家人。"
	if _needs_food() and (errand == "shopping" or not appointment_outcome.is_empty()):
		return _food_goal() + parcel
	if errand == "saturday":
		parcel += "\n" + (_food_goal() if not _has_groceries else "登记后带菜回家。")
	if _offered_reschedule:
		return "朝登记台再按 E，确认改到明早。" + parcel
	if not _took_document:
		return "先拿门旁台边的资料袋，朝它按 E。" + parcel
	var timing := "\n登记还剩 %d 秒。" % ceili(remaining) if remaining > 0.0 else "\n错过了时段，仍可在前台改约。"
	if not _confirmed_sign:
		var directions := "沿盲道去社区健康中心，先摸读门牌。"
		if not _left_home:
			directions = "沿脚边的凸条出门，按住 X 可以确认。"
		return directions + timing + parcel
	return "沿走廊扶栏去登记台。" + timing + parcel

func thought_text() -> String:
	if _meal != null:
		return _meal.thought()
	if is_instance_valid(_checklist) and _checklist.visible:
		return _checklist.remembered() if not _checklist.remembered().is_empty() else "摸一摸这两行盲文。"
	if _needs_food() and (errand == "shopping" or not appointment_outcome.is_empty()):
		return _food_goal()
	return super.thought_text()

func _build_people() -> void:
	for route: Dictionary in layout.data["npcs"]:
		var role := StringName(route["role"])
		var npc := walker_at(role, Layout.point(route["from"], 0.025), Layout.point(route["to"], 0.025),
			float(route["speed"]), float(route["phase"]), _ask_neighbor.bind(route), String(route.get("escort_offer", "")))
		npc.name = String(route["id"])
		npc.set_meta("knowledge", route.get("knowledge", "附近情况"))
		npc.endpoint_pause = 0.22 if role == &"busy" else 0.72
		if role == &"hostile" or role == &"push":
			npc.set_meta("managed_contact", true)
			npc.body_entered.connect(_crowd_bump.bind(npc))

func _ask_neighbor(route: Dictionary) -> void:
	if route.id == "host" and _meal != null:
		_meal.ask_host()
		return
	var line := String(route.dialogue)
	if _asked.has(route.id):
		line = String(route.get("follow_up", line))
	_asked[route.id] = true
	if route.has("target") and points.has(route.target):
		if _directions.get("target", "") != route.target or not _directions.verified:
			_directions = {"target":route.target, "source":route.label, "verified":false,
				"confirmed_msec":Time.get_ticks_msec()}
			_orientation.record_interaction(line, StringName(route.target), 0.54)
		condition.confirm(0.56)
	answer(line)

func _crowd_bump(body: Node3D, npc: CrowdWalker) -> void:
	if body != perception.player or _incident_left > 0.0 or _push_spent:
		return
	if perception.interrupt(npc.global_position):
		_push_spent = true
		_incident_left = 3.0
		condition.surprise(0.16)
		# 走推挤通道：直接加 velocity 会被摩擦立刻磨掉，"被撞开"就只是字幕。
		perception.player.apply_shove((perception.player.global_position - npc.global_position).normalized() * 1.6)
		perception.player.react_camera_impact("bump", 0.45)
		answer("你干嘛？你眼睛瞎呀！")
		_orientation.disorient()

func _build_traffic() -> void:
	for route: Dictionary in layout.data["vehicles"]:
		var car := SilentVehicle.new()
		car.name = route["id"]
		car.setup(Layout.point(route["from"]), Layout.point(route["to"]), float(route["speed"]), &"car", float(route["phase"]))
		car.audible = bool(route.get("audible", true))
		car.incident_handler = _traffic_contact
		add_child(car)
		_vehicles.append(car)
	for row: Dictionary in layout.data["crossings"]:
		var id := String(row["id"])
		var center := Layout.coord(row["center"])
		var size := Vector2(float(row["span"]), float(row["width"]))
		var along_x: bool = row["axis"] == "x"
		if not along_x:
			size = Vector2(size.y, size.x)
		var band := Rect2(center - size * 0.5, size)
		var nearby: Array[SilentVehicle] = []
		for car in _vehicles:
			if Geometry2D.segment_intersects_segment(Vector2(car.travel_from.x, car.travel_from.z),
					Vector2(car.travel_to.x, car.travel_to.z), center - size * 0.5, center + size * 0.5) != null:
				nearby.append(car)
		_crossings[id] = {"area": band, "cars": nearby, "state": 0, "left": 0.0, "axis_x": along_x}
		var direction: Vector2 = Vector2.RIGHT if along_x else Vector2.DOWN
		var sideways := direction.orthogonal()
		for side in [-1.0, 1.0]:
			_build_crossing_edge(id, center, direction, sideways, float(side), float(row["span"]), float(row["width"]))
			var outside: Vector2 = center + direction * (float(row["span"]) * 0.5 + 1.15) * float(side) + sideways * 0.82
			var other: Vector2 = center - direction * (float(row["span"]) * 0.5 + 0.75) * float(side)
			sign_at("过街按钮 " + id, Vector3(outside.x, 1.10, outside.y), "请求过街",
				_request_crossing.bind(id, Vector3(other.x, 1.2, other.y)))

func _build_crossing_edge(id: String, center: Vector2, direction: Vector2, sideways: Vector2,
		side: float, span: float, width: float) -> void:
	var edge := center + direction * side * span * 0.5
	var walking_x := absf(direction.x) > 0.5
	var ramp_center := edge + direction * side * 0.56
	var size := Vector3(1.16, 0.08, width) if walking_x else Vector3(width, 0.08, 1.16)
	var ramp := _add_structure(id + "缓坡", Vector3(ramp_center.x, -0.053, ramp_center.y), size, &"concrete")
	ramp.set_meta("tactile_point_check", layout.is_tactile)
	if walking_x:
		ramp.rotation.z = -side * atan2(0.027, 1.16)
	else:
		ramp.rotation.x = side * atan2(0.027, 1.16)
	for edge_side in [-1.0, 1.0]:
		var curb_at := edge + sideways * float(edge_side) * (width * 0.5 + 1.1)
		var curb_size := Vector3(0.26, 0.21, 1.65) if walking_x else Vector3(1.65, 0.21, 0.26)
		_add_structure(id + "路缘", Vector3(curb_at.x, 0.078, curb_at.y), curb_size, &"concrete")

func _request_crossing(id: String, target: Vector3) -> void:
	var crossing: Dictionary = _crossings[id]
	if int(crossing["state"]) > 0:
		answer("现在可以过街。" if int(crossing["state"]) == 2 else "请等道路清空。")
		return
	crossing["state"] = 1
	crossing["left"] = WAIT_BEFORE_WALK
	crossing["target"] = target
	answer("已请求过街。等对面的短提示音。")

func update_life(delta: float) -> void:
	_bench_sound_left = maxf(0.0, _bench_sound_left - delta)
	var player := perception.player
	_incident_left = maxf(0.0, _incident_left - delta)
	if layout.data.is_empty():
		return
	var at := Vector2(player.global_position.x, player.global_position.z)
	_tick_trip(delta, at)
	_tick_passage(at, delta)
	if _meal != null:
		_meal.update(delta, active_region().id == "property_hall")
	if not layout.data.is_empty() and not layout.on_road(player.global_position) and player.is_on_floor():
		_safe_position = player.global_position
	_tick_crossings(delta, at)
	if is_instance_valid(_sound):
		_sound.update_listener(active_region(), delta)
	if is_instance_valid(_checklist):
		_checklist.update_memory(delta)
		var interrupted := perception.interruption > 0.0
		if interrupted and not _was_interrupted:
			_checklist.distract()
		_was_interrupted = interrupted

func _tick_trip(delta: float, at: Vector2) -> void:
	var works: Dictionary = layout.data["roadworks"]
	if errand == "delivery":
		_tick_rack(delta, at, works)
		var step := perception.player.global_position.distance_to(_last_step)
		if step < 1.0:
			_trip_meters += step
		_last_step = perception.player.global_position
	if layout.day.works and not _works_seen and Layout.rectangle(works["approach_rect"]).has_point(at) and _contacted_work_barrier():
		_notice_roadworks()
	if not _warned_awning and _needs_food() and at.distance_to(Vector2(28.7, 76.9)) < 3.8:
		_warned_awning = true
		var guard_hint := "按住「护身」" if TlaInput.touch_enabled() else "按住 B"
		answer("摊主：东侧摊边有遮棚横杆和空筐。沿凸条能绕；进摊边先慢走，%s护身。" % guard_hint, 4.5)
	if not _took_document or not appointment_outcome.is_empty():
		return
	if not _left_home and at.x > 24.6 and at.x < 29.8 and at.y > 10.5 and at.y < 15.0:
		_left_home = true
		_thought_note = "过街前找缓坡旁的按钮。也可以请邻居陪走一段。"
		answer("脚下的凸条接上了院里的路。到缓坡边，朝声音按钮按 E，再听对面的通行声。", 4.9)
	tick_appointment(delta)
	if not _time_warned and remaining <= float(layout.data["appointment"]["warning_seconds"]):
		_time_warned = true
		answer("快到点了。我手里这袋资料都捏皱了。赶得上就登记，赶不上也能改约。", 4.1)

func _contacted_work_barrier() -> bool:
	var player := perception.player
	var touched := player.active_touch.contact_body
	if is_instance_valid(touched) and touched.get_meta("orientation_subject", &"") == &"roadworks":
		return true
	for i in player.get_slide_collision_count():
		var body := player.get_slide_collision(i).get_collider() as StaticBody3D
		if is_instance_valid(body) and body.get_meta("orientation_subject", &"") == &"roadworks":
			return true
	return false

func _tick_crossings(delta: float, at: Vector2) -> void:
	for crossing: Dictionary in _crossings.values():
		var state := int(crossing["state"])
		if state == 0:
			continue
		crossing["left"] = float(crossing["left"]) - delta
		var area: Rect2 = crossing["area"]
		if state == 1:
			var clear := true
			for car: SilentVehicle in crossing["cars"]:
				var p := Vector2(car.global_position.x, car.global_position.z)
				var outside := not area.grow(2.23).has_point(p)
				car.set_crossing_hold(outside)
				clear = clear and outside
			if clear and float(crossing["left"]) <= 0.0:
				crossing["state"] = 2
				crossing["left"] = WALK_WINDOW
				cue(crossing["target"], WALK_SIGNAL, -11.0)
				answer("通行提示：可以过街。到了对面的路缘，继续找盲道。")
		elif float(crossing["left"]) <= 0.0 and not area.has_point(at):
			crossing["state"] = 0
			for car: SilentVehicle in crossing["cars"]:
				car.set_crossing_hold(false)

func _traffic_contact(body: Node3D) -> void:
	if not body is FirstPersonPlayer or _incident_left > 0.0 or completed:
		return
	_incident_left = 3.0
	condition.surprise(0.22)
	body.set_deferred("global_position", _safe_position)
	body.set_deferred("velocity", Vector3.ZERO)
	answer("你退回最近的人行道。资料还在。可以等提示音，或者换一个路口。")
