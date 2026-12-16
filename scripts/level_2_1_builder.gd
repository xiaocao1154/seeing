extends StructureBuilder
class_name Level21Builder

# 2-1「盲道上的车」— 把"盲道被占用"直接做成关卡结构。
#
# 现实依据：中国城市的盲道占用是长期、普遍、被媒体反复实测的问题。
# 占用者不是抽象障碍，是具体的四样东西——共享单车倒成一片、汽车停在盲道上、
# 快递纸箱堆在店门口、摊位把桌面摆到盲道中间。这一关一样不少。
#
# 关卡的核心不是"躲开障碍"，而是**每一步绕行都要你离开盲道**：
#   · 盲道常亮，是唯一稳定的路线。
#   · 但它在四处被截断，你必须离开它绕行。
#   · 一离开，就没有线了——你只能靠敲。
#   · 而绕行区里还站着行道树、电线杆、无盖井。
# 这就是现实里那句"盲道走一百米要绕十几次"的可玩版本。
#
# 出口标识：断线（gap）——一条被截断的线。

func build() -> void:
	# 街道：长 70m，宽 7.2m。两侧是墙，中间是人行道。
	_add_structure("S21-FLOOR", Vector3(32.0, -0.12, 0.0), Vector3(70.0, 0.24, 7.2), &"wood")
	_add_structure("S21-WALL-N", Vector3(32.0, 1.6, 3.7), Vector3(70.0, 3.2, 0.2), &"wood")
	_add_structure("S21-WALL-S", Vector3(32.0, 1.6, -3.7), Vector3(70.0, 3.2, 0.2), &"wood")
	_add_structure("S21-WALL-BACK", Vector3(-3.1, 1.6, 0.0), Vector3(0.2, 3.2, 7.4), &"wood")
	_add_structure("S21-WALL-FRONT", Vector3(67.1, 1.6, 0.0), Vector3(0.2, 3.2, 7.4), &"wood")

	# 盲道：常亮。是全关唯一不靠声呐的路线。
	var path := StreetProps.tactile_strip_lit("S21-BLIND-PATH", 54.0, 29.0, 0.42)
	add_child(path)

	# --- 四处占用。每一处都压在中轴线上，绕行方向各不相同 ---
	# 1) 共享单车倒成一片（往南绕）
	var pile := StreetProps.shared_bike_pile("S21-BIKE-PILE", 5)
	add_child(pile)
	pile.position = Vector3(12.0, 0.0, 0.15)

	# 2) 汽车停在盲道上（往北绕）
	var car := StreetProps.parked_car("S21-PARKED-CAR")
	add_child(car)
	car.position = Vector3(20.0, 0.0, 0.55)
	car.rotation_degrees.y = 4.0

	# 3) 快递纸箱堆在店门口（往北绕，但北边有水坑盖）
	var parcels := StreetProps.parcel_stack("S21-PARCELS")
	add_child(parcels)
	parcels.position = Vector3(29.0, 0.0, -0.35)

	# 4) 占道摊位（桌面 + 遮阳伞，往南绕）
	var stall := StreetProps.street_stall("S21-STALL")
	add_child(stall)
	stall.position = Vector3(38.0, 0.0, 0.20)

	# 5) 施工围挡：横在路中间的一段铁皮。没有反光条，没有围栏，就一块板。
	_add_structure("S21-HOARDING", Vector3(47.0, 1.10, 0.0), Vector3(0.14, 2.20, 3.40),
		&"metal")

	# --- 绕行区里的"第二层"：你一离开盲道，就会撞上的东西 ---
	var tree_a := StreetProps.roadside_tree("S21-TREE-A")
	add_child(tree_a)
	tree_a.position = Vector3(13.6, 0.0, -2.95)

	var pole := StreetProps.utility_pole("S21-POLE")
	add_child(pole)
	pole.position = Vector3(21.2, 0.0, 2.75)

	var tree_b := StreetProps.roadside_tree("S21-TREE-B")
	add_child(tree_b)
	tree_b.position = Vector3(38.8, 0.0, -2.60)

	# 无盖井：绕纸箱往南走会踩到。旁边给一个安全的井盖做对照。
	var safe_cover := PropFactory.manhole_cover("S21-MANHOLE-SAFE")
	add_child(safe_cover)
	safe_cover.position = Vector3(10.5, 0.0, -2.55)

	var hole := Hazard.new()
	hole.name = "S21-OPEN-MANHOLE"
	hole.style = &"open_manhole"
	hole.death_reason = "井盖没了。你绕开一个纸箱，掉进了另一个洞。"
	add_child(hole)
	hole.position = Vector3(29.8, 0.0, -2.35)

	# 灯柱：给这条街一点节奏，也是轻敲时最稳的近景反馈。
	for i in range(7):
		var x := 5.0 + float(i) * 8.5
		_add_structure("S21-LAMP-%d" % i, Vector3(x, 1.6, 3.25),
			Vector3(0.10, 3.2, 0.10), &"metal")

	# --- 会说话的两块牌。不敲是黑的——被忽视的话，得先敲一下才看得见。 ---
	_add_board("S21-BOARD-A", "盲道被占用，是常态。", Vector3(5.5, 0.0, 2.55))
	_add_board("S21-BOARD-B", "绕开一个，还有下一个。", Vector3(44.0, 0.0, -2.55))

	# 出口：断线符号
	var exit := LevelExit.new()
	exit.name = "S21-EXIT"
	add_child(exit)
	exit.position = Vector3(58.0, 0.0, 0.0)
	exit.setup(6, &"gap", "人行道走完了。")

func _add_board(obj_name: String, text: String, pos: Vector3) -> void:
	var board := StreetProps.notice_board(obj_name, text)
	add_child(board)
	board.position = pos
	# 牌面本身在本地 XY 平面；转 90° 后沿 Z 展开，正好立在通道边缘不挡路。
	board.rotation_degrees.y = 90.0
