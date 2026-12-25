extends RefCounted
class_name NeighborhoodLayout

const FILE := "res://data/v4_neighborhood.json"
const DAYS := "res://data/community_days.json"
const DAY_KEYS := {14:"ordinary", 15:"market", 16:"works", 17:"saturday", 18:"before", 19:"after", 20:"sunday"}

var data: Dictionary
var day: Dictionary
var _areas: Array[Dictionary] = []
var _tiles: Array[Dictionary] = []
var passage: Rect2

func load_data(level_id := 14) -> bool:
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(FILE)) != OK or not json.data is Dictionary:
		push_error("社区布置读取失败：" + json.get_error_message())
		return false
	data = json.data
	passage = rectangle(data.underpass.rect)
	var config := JSON.new()
	if config.parse(FileAccess.get_file_as_string(DAYS)) != OK or not DAY_KEYS.has(level_id):
		push_error("缺少社区情境配置")
		return false
	day = config.data["days"][DAY_KEYS[level_id]]
	for layer in day.get("layers", []):
		var changes: Dictionary = config.data["layers"][layer]
		for group in changes:
			if group == "noise":
				for area: Dictionary in data["regions"]:
					area["noise"] = changes["noise"].get(area["id"], area["noise"])
			else:
				if not data.has(group):
					data[group] = []
				data[group].append_array(changes[group])
	data["spawn"] = day.get("spawn", data["spawn"])
	data["points"] = data["points"].filter(func(row: Dictionary) -> bool:
		return not day.get("hidden_points", []).has(row.id) and (
			not day.has("active_points") or day.active_points.has(row.id)))
	if not day["works"]:
		data["points"] = data["points"].filter(func(row): return row.id != "works_notice")
	if not day["guide"]:
		data["npcs"] = data["npcs"].filter(func(row): return row.id != "courtyard_local")
	if not day["works"]:
		for npc in data["npcs"]:
			if npc.id == "side_lane_local":
				npc.dialogue = "物业前面的小巷可以通行。东口有一小段金属扶手。"
	_areas.clear()
	_tiles.clear()
	for row: Dictionary in data["regions"]:
		_areas.append({"area": rectangle(row["rect"]), "data": row})
	for path: Dictionary in data["tactile_paths"]:
		var points: Array = path["points"]
		for i in range(points.size() - 1):
			_tiles.append({
				"a": coord(points[i]), "b": coord(points[i + 1]), "reach": float(path["width"]) * 0.5,
			})
	return true

static func coord(value: Array) -> Vector2:
	return Vector2(float(value[0]), float(value[1]))

static func point(value: Array, y := 0.0) -> Vector3:
	return Vector3(float(value[0]), y, float(value[1]))

static func rectangle(value: Array) -> Rect2:
	var from := Vector2(float(value[0]), float(value[1]))
	var to := Vector2(float(value[2]), float(value[3]))
	return Rect2(from, to - from)

func region_at(at: Vector3) -> Dictionary:
	var p := Vector2(at.x, at.z)
	for area in _areas:
		var rect: Rect2 = area["area"]
		if rect.has_point(p):
			return area["data"]
	return {"id": "street", "label": "社区人行道", "noise": 0.43, "familiarity": 0.47, "space": "street"}

func on_road(at: Vector3) -> bool:
	var p := Vector2(at.x, at.z)
	if passage.has_point(p):
		return false
	for road: Dictionary in data["roads"]:
		if rectangle(road["rect"]).has_point(p):
			return true
	return false

func tactile_point(at: Vector3) -> Vector3:
	var p := Vector2(at.x, at.z)
	for segment in _tiles:
		var closest := Geometry2D.get_closest_point_to_segment(p, segment["a"], segment["b"])
		if p.distance_squared_to(closest) <= float(segment["reach"]) ** 2:
			return Vector3(snappedf(closest.x, 0.18), 0.046, snappedf(closest.y, 0.18))
	return Vector3.INF

func is_tactile(at: Vector3) -> bool:
	return tactile_point(at) != Vector3.INF
