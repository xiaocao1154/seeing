extends LifeLevel
class_name Level33Builder

const HOME := Vector3(3.2, 1.99, -1.5)
const NEIGHBOR := Vector3(24.6, 1.24, 2.35)
const UPPER := 0.75
const CONNECTOR_START := 11.0
const CONNECTOR_LENGTH := 3.0

var returned_container := false

func build() -> void:
	start_life(13, "把饭盒还给邻居，再回家。", "先找到楼下邻居。靠右能下台阶，回程从另一侧的缓坡上去。")
	start = Vector3(1.35, UPPER + 0.04, 0)
	_add_structure("上层连廊", Vector3(5.0, UPPER - 0.12, 0), Vector3(12, 0.24, 9.4), &"concrete")
	floor_patch("邻居院子", 21.0, 0, 14.0, 9.4, &"concrete")
	for z in [-4.6, 4.6]:
		wall("围墙 %.1f" % z, 13.5, z, 29.0, 0.22)
	wall("连廊西侧", -0.92, 0, 0.18, 9.4)
	wall("院子东侧", 27.9, 0, 0.18, 9.4)
	wall("坡道和楼梯间的隔墙", 12.5, 0, 3.25, 0.58)
	_build_stairs()
	_build_ramp()
	sign_at("台阶底回程提示", Vector3(14.85, 1.22, 2.54), "摸读回程牌",
		func() -> void: answer("这边是下行台阶。回上层请沿院边找到另一侧的缓坡。"))
	sign_at("自家门口", HOME, "摸门把手 / 回家", _try_home)
	sign_at("邻居门牌", NEIGHBOR, "摸门牌 / 还饭盒", _return_container)
	finish_geometry()

func _build_stairs() -> void:
	const STEPS := 5
	var depth := CONNECTOR_LENGTH / STEPS
	for i in range(STEPS):
		var surface_y := UPPER * float(STEPS - 1 - i) / STEPS
		var x := CONNECTOR_START + (float(i) + 0.5) * depth
		_add_structure("台阶 %d" % (i + 1), Vector3(x, surface_y - 0.15, 2.43),
			Vector3(depth, 0.30, 4.22), &"concrete")
		_add_structure("梯级扶手 %d" % (i + 1), Vector3(x, surface_y + 0.93, 4.02),
			Vector3(depth + 0.04, 0.24, 0.14), &"metal")
	var rail_start := _add_structure("上段金属扶手", Vector3(10.1, UPPER + 0.96, 4.02),
		Vector3(1.8, 0.24, 0.14), &"metal")
	register_landmark(rail_start, &"hall_rail", "金属扶手", "连廊")

func _build_ramp() -> void:
	var angle := atan2(UPPER, CONNECTOR_LENGTH)
	var ramp := _add_structure("院子缓坡", Vector3(12.5 - sin(angle) * 0.12,
		UPPER * 0.5 - cos(angle) * 0.12, -2.43),
		Vector3(Vector2(CONNECTOR_LENGTH, UPPER).length() + 0.06, 0.24, 4.22), &"concrete")
	ramp.rotation.z = -angle
	var rail := _add_structure("缓坡口横纹扶栏", Vector3(14.8, 0.92, -4.02),
		Vector3(1.60, 0.24, 0.14), &"metal")
	register_landmark(rail, &"ramp_rail", "横纹扶栏", "缓坡口")

func environment_at(p: Vector3) -> Vector2:
	return Vector2(0.16, 0.8) if p.x < 11.0 else Vector2(0.26, 0.55)

func information() -> String:
	if returned_container:
		return "饭盒已经还了。从安静一侧的缓坡回到自家门口。"
	return "把洗干净的饭盒送到院子另一头的门口。"

func _return_container() -> void:
	if returned_container:
		answer("邻居：饭盒已经收到了。回去走缓坡，夜里台阶不好找。")
		return
	returned_container = true
	_thought_note = "饭盒还了。回去走缓坡，到了扶栏就知道坡从哪边上。"
	answer("邻居接过饭盒。你听见盒盖轻轻合上。回家时可以走另一侧缓坡。", 4.2)

func _try_home() -> void:
	if not returned_container:
		answer("这是自己的门。先把饭盒还了再回来。")
		return
	finish_task("摸到熟悉的门把手。今天的路走完了。")
