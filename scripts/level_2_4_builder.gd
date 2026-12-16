extends StructureBuilder
class_name Level24Builder

# 2-4「站台」— 三种感官各管一件事，少一样就走不出去。
#
# 现实依据：
#   · 站台边缘的黄线只是一道漆。盲人"摸不到它"，真正起作用的是脚下那条提示盲道；
#     而提示盲道经常铺不到边，或者被柱子、座椅、广告灯箱截断。
#   · 地铁站里的人流不会为你让路。被撞、被推、被带着走偏，比撞墙常见得多。
#   · 出口、设备间、换乘通道，全靠牌子上那几个字区分——而牌子上的盲文
#     做不做、做在什么高度、有没有被箱子挡住，全看这个站当年怎么验收的。
#
# 所以这一关要三样东西一起用：
#   1) 敲地 —— 知道有东西（声呐）
#   2) 沿墙摸行（按住 Shift）—— 保持在线，不偏（触觉 + 连续回波）
#   3) 摸读牌子（E）—— 知道"是什么"（触觉读识）
#
# 两个门洞长得一模一样。只靠敲，你只知道"这里有两个洞"；
# 要选对，必须停下来摸牌子。而站台上停下来，是会被撞的。
#
# 出口标识：楼梯（stair）。

const PLATFORM_END: float = 58.0
const DOOR_A_X: float = 34.0
const DOOR_B_X: float = 48.0

func build() -> void:
	# 站台本体。南边到 z=-4 就是边缘，再往南是轨道——没有地板。
	_add_structure("S24-FLOOR", Vector3(27.5, -0.12, 0.0), Vector3(61.0, 0.24, 8.0), &"wood")
	_add_structure("S24-WALL-N", Vector3(27.5, 1.6, 4.1), Vector3(61.0, 3.2, 0.2), &"wood")
	_add_structure("S24-WALL-W", Vector3(-3.1, 1.6, 0.0), Vector3(0.2, 3.2, 8.4), &"wood")
	_add_structure("S24-WALL-E", Vector3(58.1, 1.6, 0.0), Vector3(0.2, 3.2, 8.4), &"wood")

	# 站台边缘的提示盲道：唯一"摸得到"的边界。
	# 铺在 z=-2.9，离边沿还有 1.1m——真实站台也是这么留的余量。
	var warn := StreetProps.tactile_strip_lit("S24-EDGE-WARN", PLATFORM_END + 2.0, 27.5, 0.48)
	add_child(warn)
	warn.position.z = -2.90

	# 黄线：只是漆。画在 z=-3.6，踩过去就是轨道。
	_floor_line("S24-YELLOW-LINE", -3.60)
	# 站台边沿本体：地板到这里就断了，再往南是空的。
	_floor_line("S24-EDGE", -3.98)
	# 轨道侧：踩过边沿即坠落。触发盒比视觉窄，留半步反应。
	var fall := Hazard.new()
	fall.name = "S24-TRACK-FALL"
	fall.style = &"open_manhole"
	fall.death_reason = "脚下没有站台了。黄线只是一道漆，你摸不到它。"
	add_child(fall)
	fall.position = Vector3(27.5, 0.0, -4.60)
	var fc := fall.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if fc != null:
		var fs := BoxShape3D.new()
		fs.size = Vector3(61.0, 0.1, 1.5)
		fc.shape = fs

	# 立柱：站台的标准配置，也是摸行时最可靠的近景参照。
	# 后两根柱子往来路挪，避开设备间和出口的门洞。
	var pillars: Array[float] = [8.0, 21.0, 31.0, 45.0]
	for i in pillars.size():
		var x := pillars[i]
		_add_structure("S24-PILLAR-%d" % i, Vector3(x, 1.6, 2.90),
			Vector3(1.10, 3.2, 1.10), &"metal")

	# 两个一模一样的门洞。差别只在牌子上。
	_build_doorway(DOOR_A_X, true)
	_build_doorway(DOOR_B_X, false)

	# 触摸牌：贴在门洞南侧立柱的正面，朝向来路。
	_add_plate("S24-PLATE-A", "设备间 非工作人员勿入", DOOR_A_X - 0.20, 1.55)
	_add_plate("S24-PLATE-B", "3 号出口 换乘 2 号线", DOOR_B_X - 0.20, 1.55)

	# 人流：四股，横穿站台中部，速度和相位都不同。
	# 他们不追你、不停下、不道歉——只是走过去，把你挤偏。
	_add_walker("S24-CROWD-1", 2.0, 52.0, 0.90, 1.30, 0.00)
	_add_walker("S24-CROWD-2", 54.0, 4.0, -0.70, 1.55, 0.35)
	# 南侧门柱延伸到 z=1.28，路线还要为整个行人碰撞体留出宽度。
	_add_walker("S24-CROWD-3", 2.0, 52.0, 0.28, 1.10, 0.62)
	_add_walker("S24-CROWD-4", 54.0, 4.0, -1.50, 1.42, 0.85)

	# 会说话的牌子
	var board := StreetProps.notice_board("S24-BOARD", "黄线只是漆，你摸不到。", 2.0)
	add_child(board)
	board.position = Vector3(6.0, 0.0, 3.40)
	board.rotation_degrees.y = 90.0

	# 出口：正确的那个门洞后面
	var exit := LevelExit.new()
	exit.name = "S24-EXIT"
	add_child(exit)
	# 判定盒完全放在门内，避免擦过南侧门柱时隔墙通关。
	exit.position = Vector3(DOOR_B_X + 1.35, 0.0, 2.45)
	for child in exit.get_children():
		if child is CollisionShape3D:
			(child.shape as BoxShape3D).size = Vector3(1.1, 2.8, 1.0)
	exit.setup(9, &"stair", "3 号出口。")

# dead_end = true 时门洞后面是一堵墙：走过去会撞上，得回头。
func _build_doorway(x: float, dead_end: bool) -> void:
	var tag := "A" if dead_end else "B"
	_add_structure("S24-DOOR%s-L" % tag, Vector3(x, 1.6, 1.45),
		Vector3(0.34, 3.2, 0.34), &"metal")
	_add_structure("S24-DOOR%s-R" % tag, Vector3(x, 1.6, 3.45),
		Vector3(0.34, 3.2, 0.34), &"metal")
	_add_structure("S24-DOOR%s-TOP" % tag, Vector3(x, 2.95, 2.45),
		Vector3(0.34, 0.50, 2.34), &"metal")
	# 门洞里的地面：凹进去 2.2m
	_add_structure("S24-DOOR%s-FLOOR" % tag, Vector3(x + 1.10, -0.12, 2.45),
		Vector3(2.20, 0.24, 1.90), &"wood")
	_add_structure("S24-DOOR%s-SIDE-N" % tag, Vector3(x + 1.10, 1.6, 3.45),
		Vector3(2.20, 3.2, 0.20), &"wood")
	_add_structure("S24-DOOR%s-SIDE-S" % tag, Vector3(x + 1.10, 1.6, 1.45),
		Vector3(2.20, 3.2, 0.20), &"wood")
	if dead_end:
		_add_structure("S24-DOOR%s-BACK" % tag, Vector3(x + 2.10, 1.6, 2.45),
			Vector3(0.20, 3.2, 1.90), &"metal")

func _add_plate(obj_name: String, text: String, x: float, z: float) -> void:
	var plate := TouchPlate.new()
	plate.name = obj_name
	plate.setup(text, 0.64)
	add_child(plate)
	plate.position = Vector3(x, 1.25, z)

func _add_walker(obj_name: String, x0: float, x1: float, z: float, spd: float,
		phase: float) -> void:
	var w := CrowdWalker.new()
	w.name = obj_name
	w.setup(Vector3(x0, 0.0, z), Vector3(x1, 0.0, z), spd, phase)
	add_child(w)

func _floor_line(obj_name: String, z: float) -> void:
	var pts := PackedVector3Array()
	pts.append(Vector3(-3.0, 0.02, z))
	pts.append(Vector3(PLATFORM_END, 0.02, z))
	pts.append(Vector3(-3.0, 0.02, z + 0.12))
	pts.append(Vector3(PLATFORM_END, 0.02, z + 0.12))
	var mi := MeshInstance3D.new()
	mi.name = obj_name
	EdgeMeshFactory.apply_mesh(mi, EdgeMeshFactory.segments(pts))
	mi.material_override = EdgeMeshFactory.line_material(
		TlaConfig.visual.wire_hidden.lerp(TlaConfig.visual.wire_lit, 0.50))
	add_child(mi)
