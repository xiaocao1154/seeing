extends StructureBuilder
class_name Level14Builder

# 1-4「湿回廊」— 三根导管，只有一根通向门。
#
# 前几关的导管都是"找到那根管子"；这里升级成"找到那根**通**的管子"。
# 三根外形一样的金属管并排，敲错了也会跑波头、也会响，只是远端什么都没照到。
# 失败的反馈必须和成功同构，否则玩家只能靠猜——这就是真假导管的设计要点。
#
# 另外加入第一处致命物：无盖井。旁边特意放一个安全的井盖做对照，
# 让玩家学会"圆的轮廓不一定是安全的，得看清有没有盖"。
#
# 出口标识：波纹（本章主题是水与传导）。

func build() -> void:
	# 西墙退到出生点后方一米，东侧门洞仍与走廊对齐。
	_build_room_x("S4-00", 2.5, 7.0, 6.0, false, true, &"wood")
	_build_corridor_x("C4-A", 6.0, 14.0, 2.6, &"wood")
	_build_room_x("S4-01", 20.0, 12.0, 10.0, true, true, &"wood")
	_build_corridor_x("C4-B", 26.0, 32.0, 2.6, &"wood")
	_build_room_x("S4-02", 35.0, 6.0, 6.0, true, false, &"wood")

	_add_structure("S4_00_Pillar", Vector3(2.0, 1.0, 1.2), Vector3(0.4, 2.0, 0.4), &"metal")

	# 盲道砖：把玩家从起点引到主厅。这是"看得见的路线"，也是剧情关的伏笔。
	_add_prop(PropFactory.tactile_strip("C4-TACTILE", 8.0, 10.0))

	# 水带：波纹会抖、跑得慢，是这一关的听觉/视觉底色
	_add_structure("S4-WATER", Vector3(19.0, 0.03, 0.0), Vector3(6.0, 0.06, 8.0), &"water")

	# 三根导管。真的那根在北墙边，远端同时够得着门和锁。
	# 假的两根会跑完整段波头，但远端离门超过显影半径 2.94m——"响了，没用"。
	_add_pipe("P4-PIPE-NORTH", Vector3(21.0, 1.2, -2.0), 4.0, 9.0)
	_add_pipe("P4-PIPE-SOUTH", Vector3(16.0, 1.2, 3.5), 2.5, 10.0)
	_add_pipe("P4-PIPE-WEST", Vector3(15.0, 1.2, -3.8), 2.0, 10.0)

	# 门 + 睡着锁：必须被真导管导声完整显影过一次才醒
	var gate := _add_structure("S4-GATE", Vector3(26.3, H * 0.5, 0.0),
		Vector3(0.25, H, 2.6), &"metal", 0.0, true)
	var lock := _build_lock(Vector3(24.5, 1.1, -2.0), gate)
	lock.name = "P4-LOCK"
	lock.lock_id = &"P4-LOCK"
	lock.requires_conduction_first = true
	lock.gate_target = gate.get_node("RevealTarget")
	(lock.get_node("RevealTarget") as RevealTarget).requires_conduction = false

	# 成对出现的井盖与无盖井。先看到安全那个，才知道另一个少了什么。
	var safe_cover := PropFactory.manhole_cover("S4-MANHOLE-SAFE")
	add_child(safe_cover)
	safe_cover.position = Vector3(10.0, 0.0, -0.95)
	var hole := Hazard.new()
	hole.name = "S4-OPEN-MANHOLE"
	hole.style = &"open_manhole"
	hole.death_reason = "脚下没有盖子。水声从很深的地方回来。"
	add_child(hole)
	hole.position = Vector3(10.0, 0.0, 0.95)

	# 出口：波纹符号
	var exit := LevelExit.new()
	exit.name = "S4-EXIT"
	add_child(exit)
	exit.position = Vector3(35.0, 0.0, 0.0)
	exit.setup(4, &"wave", "地下室那头。", gate)

func _add_pipe(pipe_name: String, pos: Vector3, len: float, speed: float) -> void:
	var pipe := ConductorPipe.new()
	pipe.name = pipe_name
	pipe.start_local = Vector3.ZERO
	pipe.end_local = Vector3(len, 0.0, 0.0)
	pipe.travel_speed = speed
	add_child(pipe)
	pipe.position = pos

func _add_prop(prop: Node3D) -> void:
	add_child(prop)
