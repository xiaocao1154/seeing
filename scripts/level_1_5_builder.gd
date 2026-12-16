extends StructureBuilder
class_name Level15Builder

# 1-5「静默区」— 整关几乎全是吸音棉地板。
#
# 前面所有关卡，"敲一下就有波"是默认前提。这一关把前提抽掉：
# 站在棉上敲，什么都没有。只有踩到零星几条窄金属带才能把声音送出去。
# 于是移动本身变成解谜的一部分——玩家要一边摸索一边找"能发声的地面"。
#
# 后半段的序列锁用三种材质代替三根同材质条：地毯 / 木 / 金属。
# 顺序仍然"由短到长"，但这次短长指的是**传播距离**，要靠敲出来的波纹读。
#
# 出口标识：菱形（静默、结晶感，和前几关都不同）。

func build() -> void:
	# 西墙退到出生点后方一米，东侧门洞仍与走廊对齐。
	_build_room_x("S5-00", 2.5, 7.0, 6.0, false, true, &"wood")
	_build_corridor_x("C5-A", 6.0, 14.0, 2.4, &"foam")
	_build_room_x("S5-01", 20.0, 12.0, 10.0, true, true, &"foam")
	_build_corridor_x("C5-B", 26.0, 32.0, 2.4, &"foam")
	_build_room_x("S5-02", 35.0, 6.0, 6.0, true, false, &"wood")

	_add_structure("S5_00_Pillar", Vector3(2.0, 1.0, 1.2), Vector3(0.4, 2.0, 0.4), &"metal")

	# 四条窄金属带：站上去敲才有波。宽度 1.2m，走偏一点就踩空。
	_add_structure("M5-1", Vector3(9.0, 0.03, 0.0), Vector3(1.2, 0.06, 2.4), &"metal")
	_add_structure("M5-2", Vector3(15.5, 0.03, -1.0), Vector3(1.2, 0.06, 1.4), &"metal")
	_add_structure("M5-3", Vector3(20.0, 0.03, 1.2), Vector3(2.0, 0.06, 1.4), &"metal")
	_add_structure("M5-4", Vector3(28.5, 0.03, 0.0), Vector3(1.2, 0.06, 2.4), &"metal")

	# 三根不同材质的条，按传播距离短→长：地毯 0.4 / 木 1.0 / 金属 3.0。
	# 地毯条敲上去没有波，但锁照样认——这是"声音被吃掉也算一次应答"的反转。
	_add_bar("S5-BAR-CARPET", Vector3(17.0, 0.25, -3.5), 0.5, 0, &"carpet")
	_add_bar("S5-BAR-WOOD", Vector3(19.5, 0.50, -3.5), 1.0, 1, &"wood")
	_add_bar("S5-BAR-METAL", Vector3(22.0, 0.80, -3.5), 1.6, 2, &"metal")

	var gate := _add_structure("S5-GATE", Vector3(26.3, H * 0.5, 0.0),
		Vector3(0.25, H, 2.6), &"metal")
	var lock := ResonanceLock.new()
	lock.name = "P5-SEQ"
	add_child(lock)
	lock.position = Vector3(25.4, 1.2, 0.0)
	lock.door = gate
	lock.sequence = [0, 1, 2]

	# 危险物：垂落电线和松动广告牌。都偏离中轴线，不会误杀。
	var wire := Hazard.new()
	wire.name = "S5-LIVE-WIRE"
	wire.style = &"live_wire"
	wire.death_reason = "电线垂在盲道边上。你摸到了断口。"
	add_child(wire)
	wire.position = Vector3(12.5, 0.0, 0.85)

	var sign_hazard := Hazard.new()
	sign_hazard.name = "S5-LOOSE-SIGN"
	sign_hazard.style = &"loose_sign"
	sign_hazard.death_reason = "广告牌松了。它没有给你第二次机会。"
	add_child(sign_hazard)
	sign_hazard.position = Vector3(23.0, 0.0, 2.6)

	# 出口：菱形符号
	var exit := LevelExit.new()
	exit.name = "S5-EXIT"
	add_child(exit)
	exit.position = Vector3(35.0, 0.0, 0.0)
	exit.setup(5, &"diamond", "后院。", gate)

func _add_bar(bar_name: String, pos: Vector3, height: float, index: int,
		material_id: StringName) -> void:
	var body := _add_structure(bar_name, pos, Vector3(0.30, height, 0.30), material_id)
	body.set_meta("bar_index", index)
