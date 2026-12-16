extends StructureBuilder
class_name Level22Builder

# 2-2「静音」— 一条没有过街提示音的马路。
#
# 现实依据两条，都很硬：
#   1) 电动两轮车与新能源车低速行驶时几乎不产生可听噪声。为此有了低速提示音
#      标准，但装车率、开启率都不是 100%。盲人过街最先依赖的恰恰是"听见没有车"。
#   2) 中国绝大多数路口没有安装过街音响提示装置；装了的也常有坏的、按钮够不着的。
#
# 所以这一关不给任何提示音。你要过的不是"车流"，是"寂静"。
#
# 节奏设计（这一条决定它好不好玩，不是好不好看）：
#   车流走的是**一波一波**，不是均匀撒开。三辆车同速、相位只差 3%，
#   像现实里被同一个绿灯放行的一队车。一波刚过，你有八秒多；
#   一波来的时候，三条车道连着扫过去。
#   要学的就一件事：等这一波过去，然后快走，别在路中间停。
#
# 出口标识：车道（lane）——两条平行线，中间一段短线。

# 车道位置（沿 X）。玩家从 x<14 的人行道横穿到 x>32。
const LANE_A := 16.0
const LANE_B := 20.5
const LANE_C := 25.0
const LANE_D := 29.5
const ROAD_NEAR := 14.0
const ROAD_FAR := 32.0
# 车沿 Z 跑。23m 折返 + 4m/s → 一波过去后有 8 秒多的空档，
# 刚好够一个 3.2m/s 的人走完 18 米。
const RUN_Z := 11.4
# 端点是车身中心，边界须让开最长轿车的前后悬。
const SIDE_WALL_Z := 14.0
# 车速从 4.0 降到 3.3：同一条 23m 跑道，周期从 11.4s 拉到 13.8s，
# 空档多出两秒多。难度主要靠"看不见"制造，不该靠"来不及"制造。
const VEHICLE_SPEED := 3.3

func build() -> void:
	# 一整块地面。宁可看起来空旷，也不要让玩家掉出地板边缘卡在那里。
	_add_structure("S22-FLOOR", Vector3(25.5, -0.12, 0.0), Vector3(57.0, 0.24, SIDE_WALL_Z * 2.0), &"wood")
	_add_structure("S22-WALL-N", Vector3(25.5, 1.6, SIDE_WALL_Z), Vector3(57.0, 3.2, 0.2), &"wood")
	_add_structure("S22-WALL-S", Vector3(25.5, 1.6, -SIDE_WALL_Z), Vector3(57.0, 3.2, 0.2), &"wood")
	_add_structure("S22-WALL-BACK", Vector3(-3.1, 1.6, 0.0), Vector3(0.2, 3.2, SIDE_WALL_Z * 2.0 + 0.2), &"wood")
	_add_structure("S22-WALL-FRONT", Vector3(54.1, 1.6, 0.0), Vector3(0.2, 3.2, SIDE_WALL_Z * 2.0 + 0.2), &"wood")

	# 人行道与道路之间的隔断：只在两侧人行道有墙，中间这段是敞开的——
	# 敞开的那一段就是马路，走进去会被撞。
	_add_structure("S22-KERB-WN", Vector3(5.5, 1.6, 6.3), Vector3(17.0, 3.2, 0.2), &"wood")
	_add_structure("S22-KERB-WS", Vector3(5.5, 1.6, -6.3), Vector3(17.0, 3.2, 0.2), &"wood")
	_add_structure("S22-KERB-EN", Vector3(43.0, 1.6, 6.3), Vector3(22.0, 3.2, 0.2), &"wood")
	_add_structure("S22-KERB-ES", Vector3(43.0, 1.6, -6.3), Vector3(22.0, 3.2, 0.2), &"wood")

	# 斑马线：唯一"看得见"的路线。城市用白漆告诉看得见的人往哪走。
	var zebra := StreetProps.crosswalk("S22-ZEBRA", ROAD_FAR - ROAD_NEAR, 7.0, 0.9)
	add_child(zebra)
	zebra.position = Vector3((ROAD_NEAR + ROAD_FAR) * 0.5, 0.0, 0.0)

	# 路缘：两条沿 Z 的常亮细线，标出"人行道结束、车道开始"。
	_curb_line("S22-CURB-W", ROAD_NEAR)
	_curb_line("S22-CURB-E", ROAD_FAR)

	# --- 一波车流。相位只差 0.03，等于三辆车同时放行、同时到 ---
	# 相位 0.80 不是随手填的：玩家从出生点走到路缘大约 4.4 秒，
	# 这一波正好在第 4 秒扫过路口——他到的第一眼就是"一整队车从面前过去"，
	# 然后才明白"刚过去这一波，就是我的空档"。
	# 如果相位设成 0.55，车在开局前就走了，玩家连"有车流"都不会察觉。
	_add_vehicle("S22-CAR-A", LANE_A, 0.80, VEHICLE_SPEED, &"car", true, true)
	_add_vehicle("S22-CAR-B", LANE_B, 0.83, VEHICLE_SPEED, &"scooter", true, true)
	_add_vehicle("S22-CAR-C", LANE_C, 0.86, VEHICLE_SPEED, &"scooter", true, true)
	# 逆行的那辆：相位落在半程，专治"走到一半停下来犹豫"。
	# 速度也跟着降到 4.2，给玩家留出"看见它再退半步"的余量。
	#
	# 它是这一关唯一一辆真正静音的车（audible = false）。
	# 前两辆有引擎声，玩家会先建立起"车是能听见的"这个预期；
	# 然后这辆从背后过来，一点声音都没有。这一关要教的不是"听车"，
	# 是"听不见的车也存在"。
	_add_vehicle("S22-SCOOTER-WRONG", LANE_D, 0.708, 4.2, &"scooter", false, false)

	# 灯杆：给这条街一点纵深，也是轻敲时最稳的近景反馈。
	for i in range(5):
		var x := 1.0 + float(i) * 11.5
		_add_structure("S22-LAMP-%d" % i, Vector3(x, 1.6, 5.70),
			Vector3(0.10, 3.2, 0.10), &"metal")

	# 信号灯杆：立着，但是哑的。牌子上写的是它缺了什么。
	var signal_board := StreetProps.notice_board("S22-SIGNAL", "此路口无过街提示音。", 2.0)
	add_child(signal_board)
	signal_board.position = Vector3(13.4, 0.0, 4.60)
	signal_board.rotation_degrees.y = 90.0
	_add_structure("S22-SIGNAL-MAST", Vector3(13.4, 2.85, 4.60),
		Vector3(0.14, 2.2, 0.14), &"metal")

	# 会说话的牌子
	_add_board("S22-BOARD-A", "电动车低速，几乎无声。", Vector3(6.5, 0.0, 3.2))
	_add_board("S22-BOARD-B", "这条路上最静的东西最危险。", Vector3(46.0, 0.0, -3.2))

	# 出口：车道符号
	var exit := LevelExit.new()
	exit.name = "S22-EXIT"
	add_child(exit)
	exit.position = Vector3(46.0, 0.0, 0.0)
	exit.setup(7, &"lane", "过到马路对面。")

func _curb_line(obj_name: String, x: float) -> void:
	var pts := PackedVector3Array()
	pts.append(Vector3(x, 0.02, -11.4))
	pts.append(Vector3(x, 0.02, 11.4))
	var mi := MeshInstance3D.new()
	mi.name = obj_name
	EdgeMeshFactory.apply_mesh(mi, EdgeMeshFactory.segments(pts))
	var col := TlaConfig.visual.wire_hidden.lerp(TlaConfig.visual.wire_lit, 0.34)
	mi.material_override = EdgeMeshFactory.line_material(col)
	add_child(mi)

# forward = true：沿 +Z 行驶；false：沿 -Z（逆行）。
# 注意顺序：必须先 setup 再 add_child。
# _ready 里会按 travel_from/travel_to 把车摆到位，反过来的话车会先在原点生成，
# 而原点正是玩家的出生点——开局即被"撞死"，连原因都看不出来。
func _add_vehicle(obj_name: String, lane_x: float, phase: float, p_speed: float,
		p_kind: StringName, forward: bool, p_audible: bool = true) -> void:
	var v := SilentVehicle.new()
	v.name = obj_name
	# audible 必须在 add_child 之前设：_ready 里就要决定挂不挂引擎声
	v.audible = p_audible
	var a := Vector3(lane_x, 0.0, -RUN_Z)
	var b := Vector3(lane_x, 0.0, RUN_Z)
	if forward:
		v.setup(a, b, p_speed, p_kind, phase)
	else:
		v.setup(b, a, p_speed, p_kind, phase)
	add_child(v)

func _add_board(obj_name: String, text: String, pos: Vector3) -> void:
	var board := StreetProps.notice_board(obj_name, text)
	add_child(board)
	board.position = pos
	board.rotation_degrees.y = 90.0
