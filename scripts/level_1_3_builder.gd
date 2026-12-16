extends StructureBuilder
class_name Level13Builder

# 1-3「应答」— 序列锁。
#
# 前两关教的是"什么材质传得远"（1-1）和"墙挡得住什么"（1-2）。
# 1-3 换一个维度：**顺序**。声音不只是"有没有"，还有"先后"。
#
# 谜题：
#   1) 锁室北墙立着三根金属条，长度递增（0.6 / 1.2 / 1.8m）。
#   2) 敲它们，各自发出金属音，波纹大小也依次递增 —— 长短是能被"听/看"出来的。
#   3) 出口门锁着。门旁的共鸣锁不认"敲它自己"，只认"敲三根条的顺序"。
#   4) 正确顺序：由短到长。敲错任意一根，进度清零，提示 SEQUENCE BROKEN。
#
# 为什么是"由短到长"而不是随机密码：密码必须能从世界里读出来，
# 不能靠猜。三根条的长度差就是那句提示，不需要任何文字。

func build() -> void:
	# 西墙退到出生点后方一米，东侧门洞仍与走廊对齐。
	_build_room_x("S3-00", 2.5, 7.0, 6.0, false, true, &"wood")
	_build_corridor_x("C3-A", 6.0, 12.0, 2.6, &"wood")
	_build_room_x("S3-01", 17.0, 10.0, 8.0, true, true, &"wood")
	_build_corridor_x("C3-B", 22.0, 26.0, 2.6, &"wood")
	_build_room_x("S3-02", 29.0, 6.0, 6.0, true, false, &"wood")

	# 起点参照
	_add_structure("S3_00_Pillar", Vector3(2.2, 1.0, -1.4), Vector3(0.4, 2.0, 0.4), &"metal")

	# --- 三根金属条：长度递增，敲击顺序就是答案 ---
	# bar_index 是锁认的身份证，不是敲击顺序本身。
	_add_bar("S3-BAR-SHORT", Vector3(14.0, 0.3, -3.2), 0.6, 0)
	_add_bar("S3-BAR-MID", Vector3(16.0, 0.6, -3.2), 1.2, 1)
	_add_bar("S3-BAR-LONG", Vector3(18.0, 0.9, -3.2), 1.8, 2)

	# --- 出口门：普通门，靠序列锁打开 ---
	var gate := _add_structure("S3-01-GATE", Vector3(21.8, H * 0.5, 0.0),
		Vector3(0.25, H, 2.6), &"metal")

	# 锁本身不做可见体：它不是一个"能敲的东西"，而是这面墙的规则。
	# 所以不给它碰撞体，只挂在场景里听 strike_hit。
	var lock := ResonanceLock.new()
	lock.name = "P3-SEQ"
	add_child(lock)
	lock.position = Vector3(21.0, 1.2, 0.0)
	lock.door = gate
	lock.sequence = [0, 1, 2]

	# 空间参照，别让房间空成盒子
	_add_structure("S3_01_Pillar_A", Vector3(14.5, 1.3, 2.6), Vector3(0.5, 2.6, 0.5), &"wood")
	_add_structure("S3_01_Pillar_B", Vector3(19.5, 1.3, 2.6), Vector3(0.5, 2.6, 0.5), &"wood")
	_add_structure("S3_01_Block", Vector3(19.5, 0.4, -2.6), Vector3(1.0, 0.8, 1.0), &"carpet")
	var hyd := PropFactory.hydrant("S3-HYDRANT")
	add_child(hyd)
	hyd.position = Vector3(15.0, 0.0, 3.0)
	var cover := PropFactory.manhole_cover("S3-MANHOLE")
	add_child(cover)
	cover.position = Vector3(19.0, 0.0, 0.0)

	_build_gold_frame(Vector3(25.0, 1.5, 0.0), -90.0)
	var exit := LevelExit.new()
	exit.name = "S3-EXIT"
	add_child(exit)
	exit.position = Vector3(30.5, 0.0, 0.0)
	exit.setup(3, &"triad", "楼梯转角。", gate)

# 金属条：高度不同，敲击时 ring_count/亮度按材质走，长度差异靠几何读出来。
func _add_bar(bar_name: String, base_pos: Vector3, height: float, index: int) -> void:
	var body := _add_structure(bar_name, base_pos, Vector3(0.28, height, 0.28), &"metal")
	body.set_meta("bar_index", index)
