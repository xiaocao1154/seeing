extends StructureBuilder
class_name Level12Builder

# 1-2「薄壁」— 承接 1-1 的"金属与吸音"，换一个机制方向：**墙后面有什么**。
#
# 1-1 教的是"什么材质传得远"；1-2 教的是"墙挡得住什么、挡不住什么"。
#
# 谜题链条：
#   1) 主厅被一道薄壁封死，过不去。正对薄壁有一个共鸣锁，敲它 —— 不响应。
#      （requires_conduction_first：门还没被导声显影过，锁是睡着的）
#   2) 站在薄壁前重敲 —— 墙后浮出一个门的**轮廓**（penetrable_by_heavy，0.38 强度）。
#      轻敲什么都看不到：这是重敲第二个独占能力。
#   3) 找管子。近处那根（P2-PIPE-B）最显眼，敲它，波头跑到一半就插进一根实心柱里，
#      什么都没照到 —— 错误的敲击也有产出：你确认了那根管子不通。
#   4) 真正通的那根（P2-PIPE-A）在房间东北角，敲它，波头穿过薄壁抵达门旁，
#      门完整显影 —— 这一步同时唤醒共鸣锁。
#   5) 回去敲锁，门开，走向出口。

func build() -> void:
	# --- 空间 ---
	# 西墙退到出生点后方一米，东侧门洞仍与走廊对齐。
	_build_room_x("S2-00", 2.5, 7.0, 6.0, false, true, &"wood")
	_build_corridor_x("C2-A", 6.0, 12.0, 2.6, &"wood")
	_build_room_x("S2-01", 19.0, 14.0, 10.0, true, true, &"wood")
	_build_corridor_x("C2-B", 26.0, 30.0, 2.6, &"wood")
	_build_room_x("S2-02", 33.0, 6.0, 6.0, true, false, &"wood")

	# 起点参照物：保证出生第一敲有反馈
	_add_structure("S2_00_Pillar", Vector3(2.0, 1.0, 1.2), Vector3(0.4, 2.0, 0.4), &"metal")

	# --- 薄壁：整面封死主厅，中间嵌一道门 ---
	# 分成三段建：两段墙 + 中间的门。门是 requires_conduction（只有导声能完整显影）
	# 且 penetrable_by_heavy（重敲能透过去看轮廓）。
	_add_structure("W-THIN_N", Vector3(20.0, H * 0.5, -3.15), Vector3(0.12, H, 3.7), &"wood")
	_add_structure("W-THIN_S", Vector3(20.0, H * 0.5, 3.15), Vector3(0.12, H, 3.7), &"wood")
	var gate := _add_structure("S2-01-GATE", Vector3(20.0, H * 0.5, 0.0),
		Vector3(0.12, H, 2.6), &"metal", 0.0, true, true)

	# --- 共鸣锁：在近侧，但睡着。必须先被导声唤醒 ---
	# 锁贴到北侧：它悬在眼高，摆在 z=0 会把通往薄壁的路堵死。
	var lock := _build_lock(Vector3(18.4, 1.1, 1.2), gate)
	lock.name = "P2-LOCK"
	lock.lock_id = &"P2-LOCK"
	lock.requires_conduction_first = true
	lock.gate_target = gate.get_node("RevealTarget")
	# 锁在近侧、玩家够得着，所以它自己应该能被普通敲击照出来。
	# （1-1 的锁在棉墙后，必须靠导声才看得见；1-2 反过来。）
	(lock.get_node("RevealTarget") as RevealTarget).requires_conduction = false

	# --- 两根导管：一真一假 ---
	# 假的那根（B）近、显眼、正对入口，玩家第一敲多半是它。
	# 它远端插进一根实心柱，波头到那儿就没了 —— 一次明确但无害的失败。
	_add_structure("S2_01_BLOCK", Vector3(15.8, 1.6, -1.8), Vector3(0.8, 3.2, 0.8), &"wood")
	var pipe_b := ConductorPipe.new()
	pipe_b.name = "P2-PIPE-B"
	pipe_b.start_local = Vector3.ZERO
	pipe_b.end_local = Vector3(2.0, 0.0, 0.0)
	pipe_b.travel_speed = 10.0
	add_child(pipe_b)
	pipe_b.position = Vector3(13.0, 1.2, -1.8)

	# 真的那根（A）贴着北墙，必须走过去才够得着。
	# 位置很关键：如果它离门/锁 2.6m 以内，玩家走到锁前随便一敲就会误触导声，
	# "敲锁→重敲薄壁→找管子"前三步全被跳过。z=3.2 保证站在中轴线上敲不到它。
	var pipe_a := ConductorPipe.new()
	pipe_a.name = "P2-PIPE-A"
	pipe_a.start_local = Vector3.ZERO
	pipe_a.end_local = Vector3(3.1, 0.0, 0.0)
	pipe_a.travel_speed = 9.0
	add_child(pipe_a)
	pipe_a.position = Vector3(16.5, 1.2, 3.2)

	# --- 空间装饰：让主厅不至于空得像一个盒子 ---
	_add_structure("S2_01_Pillar_N", Vector3(15.0, 1.3, 4.2), Vector3(0.5, 2.6, 0.5), &"wood")
	_add_structure("S2_01_Pillar_S", Vector3(23.0, 1.3, -4.2), Vector3(0.5, 2.6, 0.5), &"metal")
	_add_structure("S2_01_Crate", Vector3(22.5, 0.4, 3.6), Vector3(1.0, 0.8, 1.0), &"carpet")
	var cone := PropFactory.cone("S2-CONE")
	add_child(cone)
	cone.position = Vector3(15.0, 0.0, 3.6)
	var bin := PropFactory.bin("S2-BIN")
	add_child(bin)
	bin.position = Vector3(23.5, 0.0, -3.6)

	# --- 出口 ---
	_build_gold_frame(Vector3(25.0, 1.5, 0.0), -90.0)
	var exit := LevelExit.new()
	exit.name = "S2-EXIT"
	add_child(exit)
	exit.position = Vector3(34.5, 0.0, 0.0)
	exit.setup(2, &"rings", "石膏板后面。", gate)
