extends StructureBuilder
class_name Level11Builder

# 1-1「金属与吸音」真关卡（简化尺寸）：S1-00 起点 → S1-01 校准铃 → S1-02 四材质带
# → S1-03 吸音棉盲区 + 贯穿金属管 → S1-04 出口。核心链条：撞棉墙困惑 → 发现金属管
# → 敲管口 → 波头穿棉墙到远端 → 显影出口。

const BELL_RANGE := 1.95
var _bell: StaticBody3D
var _under_bell := false
var _bell_wait := 0.0
var _ringer: AudioStreamPlayer3D

func build() -> void:
	_build_room_x("S1-00", 0.0, 6.0, 6.0, false, true, &"wood")
	_build_corridor_x("C1-A", 3.0, 13.0, 2.6, &"wood")
	_build_room_x("S1-01", 17.0, 8.0, 8.0, true, true, &"wood")
	_build_corridor_x("C1-B", 21.0, 33.0, 2.6, &"carpet")
	_build_room_x("S1-02", 38.0, 10.0, 8.0, true, true, &"wood")
	_build_corridor_x("C1-C", 43.0, 53.0, 2.8, &"wood")
	_build_room_x("S1-03", 57.5, 9.0, 9.0, true, true, &"wood")
	_build_corridor_x("C1-D", 62.0, 70.0, 2.6, &"wood")
	_build_room_x("S1-04", 73.0, 6.0, 6.0, true, false, &"wood")

	# 出生点附近必有反馈：两根近柱 + 低矮箱体 + 地面材质块。
	_add_structure("NearPillarA", Vector3(2.0, 1.0, 1.0), Vector3(0.4, 2.0, 0.4), &"metal")
	_add_structure("NearPillarB", Vector3(-2.0, 0.8, -1.0), Vector3(0.5, 1.6, 0.5), &"wood")
	_add_structure("LowBlock", Vector3(1.2, 0.25, 2.2), Vector3(0.8, 0.5, 0.8), &"carpet")
	# 具象道具：让出生第一敲就能认出"这是消防栓 / 垃圾桶"，而不是一个盒子
	var hyd := PropFactory.hydrant("S1-HYDRANT")
	add_child(hyd)
	hyd.position = Vector3(-2.6, 0.0, 2.0)
	var bin := PropFactory.bin("S1-BIN")
	add_child(bin)
	bin.position = Vector3(2.4, 0.0, -2.2)

	# --- 材质教学：两脚地板，零文字 ---
	# 玩家出生在 (0,0,0) 朝 +X。金属板覆盖 x -0.5..2.1，所以站定后的第一敲必然在板上：
	# 金属 ×3 + 波速 ×1.25 → 半径 9.0m，整间 S1-00 一次亮完。
	# 往前走到 x≈3 踩上地毯，同样的轻敲只剩 1.3m —— 这个落差本身就是教学。
	# 原坐标（-1.2, 2.0）和（2.2, 2.4）都在玩家视线与路径之外，等于没教。
	_add_structure("FloorPlateMetal", Vector3(0.8, 0.03, 0.0), Vector3(2.6, 0.06, 2.6), &"metal")
	_add_structure("FloorPatchCarpet", Vector3(4.2, 0.03, 0.0), Vector3(2.4, 0.06, 2.4), &"carpet")

	# --- 错位障碍带 ---
	# 半墙缩到 0.7m 深并贴到走廊两侧，中轴线留出 1.2m 的直通道。
	# 原先 1.7~1.8m 深的半墙把 z=0 整条路封死，玩家在黑暗里只能左右乱撞，
	# 明明有解却像"空气墙"。错位感还在（一北一南），但不再卡死人。
	_add_structure("C1A_Baffle1", Vector3(7.0, 1.2, 0.95), Vector3(0.35, 2.4, 0.7), &"wood")
	_add_structure("C1A_Baffle2", Vector3(10.2, 1.2, -0.95), Vector3(0.35, 2.4, 0.7), &"metal")
	# S1-01 铃室：可用拉绳复听，也可照常探杖通过。
	_add_structure("S1_01_Pillar_N", Vector3(14.5, 1.3, 2.4), Vector3(0.55, 2.6, 0.55), &"wood")
	_add_structure("S1_01_Pillar_S", Vector3(19.5, 1.3, -2.4), Vector3(0.55, 2.6, 0.55), &"wood")
	_add_structure("S1_01_Block", Vector3(19.0, 0.45, 2.2), Vector3(1.4, 0.9, 1.4), &"carpet")
	# P1-CHIME 校准铃抬到 2.4m：原来 y=1.05..1.95 正好卡在玩家身高上，
	# 走到铃室就被自己的校准目标挡住。
	_bell = _add_structure("P1-CHIME", Vector3(17.0, 2.4, 0.0), Vector3(0.55, 0.9, 0.55), &"metal")
	_shape_chime()

	# --- C1-B 地毯走廊（x 21→33）：高低错落障碍，地毯吸声、金属可传，选材有讲究 ---
	# 走廊从 1.8m 加宽到 2.6m，否则两侧半墙一加就没有可走的缝。
	_add_structure("C1B_Baffle1", Vector3(25.0, 1.1, -0.95), Vector3(0.3, 2.2, 0.7), &"wood")
	_add_structure("C1B_Baffle2", Vector3(29.5, 1.1, 0.95), Vector3(0.3, 2.2, 0.7), &"metal")
	_add_structure("C1B_Low", Vector3(27.2, 0.3, -1.0), Vector3(1.0, 0.6, 0.6), &"carpet")

	# --- S1-02 材质室：材质带之间立障碍，敲不同材质得到不同传播半径 ---
	_add_structure("S1_02_Maze1", Vector3(35.5, 1.3, 2.2), Vector3(0.5, 2.6, 0.5), &"metal")
	_add_structure("S1_02_Maze2", Vector3(40.5, 1.3, -2.2), Vector3(0.5, 2.6, 0.5), &"wood")
	_add_structure("S1_02_Maze3", Vector3(43.0, 0.8, 2.6), Vector3(1.2, 1.6, 1.0), &"carpet")

	# --- C1-C 走廊（x 43→53）：交错障碍，进棉墙区域前必须逐段探路 ---
	_add_structure("C1C_Baffle1", Vector3(47.0, 1.2, 0.95), Vector3(0.35, 2.4, 0.7), &"wood")
	_add_structure("C1C_Baffle2", Vector3(50.5, 1.2, -0.95), Vector3(0.35, 2.4, 0.7), &"metal")

	# S1-02 四条材质带（木/地毯/金属/水），传播距离应肉眼可辨。
	_add_structure("StripWood", Vector3(34.25, 0.03, 0.0), Vector3(2.5, 0.06, 8.0), &"wood")
	_add_structure("StripCarpet", Vector3(36.75, 0.03, 0.0), Vector3(2.5, 0.06, 8.0), &"carpet")
	_add_structure("StripMetal", Vector3(39.25, 0.03, 0.0), Vector3(2.5, 0.06, 8.0), &"metal")
	_add_structure("StripWater", Vector3(41.75, 0.03, 0.0), Vector3(2.5, 0.06, 8.0), &"water")

	# W-FOAM 吸音棉墙：北侧留 3.1m 绕行缺口。
	# 旧版只留 1.3m，玩家在黑暗里根本摸不到那条缝，直接卡在墙前。
	_add_structure("W-FOAM", Vector3(59.5, 1.6, -1.4), Vector3(0.2, H, 5.5), &"foam")

	# W-FOAM-FLOOR：棉墙脚下铺一层棉地板。
	# 没有这块地板，玩家永远"敲不到棉"——盲杖敲的是脚下地面，不是面前的墙，
	# 所以"棉吃掉声音"这件事在 1-1 从来不会发生，只会变成一句写在文档里的设定。
	# 有了它：走进棉区敲一下 → 没波、没声、杆子熄灭 → 退半步踩回木地板 → 管子通了。
	_add_structure("W-FOAM-FLOOR", Vector3(58.75, 0.03, -1.4), Vector3(1.5, 0.06, 5.5), &"foam")

	# P1-PIPE：从棉墙近端 x=55 贯穿到远端 x=62；波头独立移动，穿墙不断。
	var pipe := ConductorPipe.new()
	pipe.name = "P1-PIPE"
	pipe.start_local = Vector3.ZERO
	pipe.end_local = Vector3(7.0, 0.0, 0.0)
	pipe.travel_speed = 10.0
	add_child(pipe)
	# 从头顶架过绕行口，避免管身的碰撞盒封死吸音墙另一侧。
	# 导声距离按地面投影计算，近端点地仍能激发波头。
	pipe.position = Vector3(55.0, 2.35, 1.5)

	# 谜题终点：棉墙后侧的共鸣锁 + 出口门，二者只有金属管导声能显影。
	# 玩家先敲管 → 波头穿墙显影出锁和门 → 绕北侧缺口到墙后 → 直接敲锁 → 门消失 → 走向出口。
	var gate := _add_structure("S1-04-GATE", Vector3(66.0, 1.6, 0.0),
		Vector3(0.25, 3.2, 2.6), &"metal", 0.0, true)
	# 锁贴到走廊北侧：它在眼高，摆在正中间会把通往出口的路堵死。
	_build_lock(Vector3(63.4, 1.1, 0.85), gate)

	# S1-03 东侧门洞的金框只是"往这边走"的路标。
	_build_gold_frame(Vector3(62.15, 1.5, 0.0), -90.0)

	# S1-04 真出口。原先在 x=76 放了金框就完事，但那正好是 S1-04 的东墙，
	# 而且全工程没有任何通关判定——玩家撞墙、什么也不发生，这就是"过不了关"。
	# 现在改成房间内的出口 Area：门开后走进来即通关，标识是三横线 + 金框。
	var exit := LevelExit.new()
	exit.name = "S1-EXIT"
	add_child(exit)
	exit.position = Vector3(74.6, 0.0, 0.0)
	exit.setup(1, &"bars", "一楼大堂。门在这儿。", gate)

# 拉绳可穿过，只有高处的金属钟体参与碰撞。绳圈与钟沿共用回声淡出。
func _shape_chime() -> void:
	var target := _bell.get_node("RevealTarget") as RevealTarget
	var rim := PackedVector3Array()
	var profile := [Vector2(0.08, 0.18), Vector2(0.17, 0.08), Vector2(0.2, -0.29),
		Vector2(0.27, -0.4), Vector2(0.27, -0.44)]
	for i in 12:
		var a := TAU * i / 12.0
		var b := TAU * (i + 1) / 12.0
		var dir := Vector3(cos(a), 0, sin(a))
		var next := Vector3(cos(b), 0, sin(b))
		var last := Vector3.ZERO
		for p: Vector2 in profile:
			var here := dir * p.x + Vector3.UP * p.y
			rim.append(here)
			rim.append(next * p.x + Vector3.UP * p.y)
			if last != Vector3.ZERO and i % 2 == 0:
				rim.append(last)
				rim.append(here)
			last = here
		for theta in [a, b]:
			rim.append(Vector3(0, -0.97 + 0.095 * cos(theta), 0.078 * sin(theta)))
	rim.append_array(PackedVector3Array([Vector3.UP * 0.18, Vector3.UP * 0.58,
		Vector3.DOWN * 0.35, Vector3.DOWN * 0.875]))
	var bell := CylinderMesh.new()
	bell.height = 0.53
	bell.top_radius = 0.12
	bell.bottom_radius = 0.23
	bell.radial_segments = 12
	target.solid_mesh.position.y = -0.13
	# 原模型已绑定退出时清理，换形状时沿用同一对节点。
	target.solid_mesh.mesh = bell
	target.edge_mesh.mesh = EdgeMeshFactory.segments(rim)

# 站在铃下伸手即能碰到垂绳。铃只作声音锚点，不参与共鸣锁。
func _near_bell() -> bool:
	if not is_instance_valid(_bell):
		return false
	var player := get_tree().get_first_node_in_group("player") as FirstPersonPlayer
	if not is_instance_valid(player) or not player.is_physics_processing():
		return false
	var offset := player.global_position - _bell.global_position
	return Vector2(offset.x, offset.z).length() < BELL_RANGE

func _physics_process(delta: float) -> void:
	_bell_wait = maxf(0, _bell_wait - delta)
	var nearby := _near_bell()
	if nearby and not _under_bell:
		TlaEvents.tactile_feedback.emit("摸到一根拉绳。按 E 摇铃。")
	_under_bell = nearby

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("place") or not _near_bell():
		return
	get_viewport().set_input_as_handled()
	if _bell_wait > 0:
		return
	_bell_wait = 1.8
	(_bell.get_node("RevealTarget") as RevealTarget).trigger(1.0)
	if DisplayServer.get_name() != "headless":
		if _ringer == null:
			_ringer = AudioStreamPlayer3D.new()
			_ringer.stream = preload("res://assets/audio/chime.wav")
			_ringer.bus = AudioBus.BUS_WORLD
			_ringer.volume_db = -17
			_bell.add_child(_ringer)
		_ringer.play()
	# 金属回声沿实际房间传播，照出门洞，但不能越墙或唤醒远处的锁。
	var sonar := get_tree().get_first_node_in_group("bell_listener") as SonarSystem
	if sonar:
		sonar.bell_echo(_bell.global_position)
	TlaEvents.story_line.emit("铃声绕着柱子回来。铺地毯的那一头，声音短些。", 3.4)
