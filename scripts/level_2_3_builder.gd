extends StructureBuilder
class_name Level23Builder

# 2-3「玻璃门」— 声呐看不见的东西，不代表它不存在。
#
# 现实依据：
#   · 玻璃门必须贴防撞警示标志，这是规范要求；但商铺、写字楼大量没贴。
#   · 无障碍坡道经常被机动车、共享单车占用，成了"看得见却走不了"的设施。
#   · 盲道断头、只铺半截，是施工与验收环节的老问题。
#
# 这一关用三种"空"做递进：
#   1) 盲道在 x=20 被一辆车截断，之后**再也没有**。你得自己找路。
#   2) 商场门口的玻璃幕墙：敲它没有回波，因为它在你耳朵里是空的。
#   3) 一排隔离柱：矮、硬、间距刚好卡住盲杖的扫掠。
#
# 出口在玻璃门之后。外门可以在把手旁按 E 推开，也保留门前轻敲的原有走法。
#
# 出口标识：玻璃（pane）——一个矩形，中间一道斜线。

var _closing_shown: bool = false

func build() -> void:
	_add_structure("S23-FLOOR", Vector3(26.0, -0.12, 0.0), Vector3(58.0, 0.24, 15.0), &"wood")
	_add_structure("S23-WALL-N", Vector3(26.0, 1.6, 7.6), Vector3(58.0, 3.2, 0.2), &"wood")
	_add_structure("S23-WALL-S", Vector3(26.0, 1.6, -7.6), Vector3(58.0, 3.2, 0.2), &"wood")
	_add_structure("S23-WALL-BACK", Vector3(-3.1, 1.6, 0.0), Vector3(0.2, 3.2, 15.4), &"wood")
	_add_structure("S23-WALL-FRONT", Vector3(55.1, 1.6, 0.0), Vector3(0.2, 3.2, 15.4), &"wood")

	# 盲道：只铺到 x=20。后面没有了——不是被挡住，是压根没铺。
	var path := StreetProps.tactile_strip_lit("S23-BLIND-PATH", 18.0, 11.0, 0.42)
	add_child(path)

	# 断头的原因：一辆车停在盲道上。它横在那里，把线和路一起截断。
	var car := StreetProps.parked_car("S23-PARKED-CAR")
	add_child(car)
	car.position = Vector3(20.2, 0.0, 0.35)

	# 绕行区：树、电线杆、一个缺盖的井。
	var tree := StreetProps.roadside_tree("S23-TREE")
	add_child(tree)
	tree.position = Vector3(14.0, 0.0, -3.10)

	var pole := StreetProps.utility_pole("S23-POLE")
	add_child(pole)
	pole.position = Vector3(30.0, 0.0, 2.80)

	var hole := Hazard.new()
	hole.name = "S23-OPEN-MANHOLE"
	hole.style = &"open_manhole"
	hole.death_reason = "盲道断了，你踩到了它本来该绕过去的地方。"
	add_child(hole)
	hole.position = Vector3(29.5, 0.0, -0.60)

	# 隔离柱：商场门口的标配。矮到盲杖扫不到顶，硬到撞上去很疼。
	var bollards := StreetProps.bollard_row("S23-BOLLARDS", 7, 1.50)
	add_child(bollards)
	bollards.position = Vector3(44.0, 0.0, 0.0)

	# --- 无障碍坡道的现场：坡道在，车也在。牌子上写着请勿占用。---
	var ramp := _add_structure("S23-RAMP", Vector3(38.5, 0.28, 5.80),
		Vector3(3.20, 0.16, 1.80), &"wood")
	ramp.rotation_degrees.z = -9.0
	var ramp_bikes := StreetProps.shared_bike_pile("S23-RAMP-BIKES", 3)
	add_child(ramp_bikes)
	ramp_bikes.position = Vector3(39.4, 0.34, 5.80)

	# --- 玻璃幕墙：整面墙只有铝框和把手会亮 ---
	# 顺序不能反：GlassDoor 在 _ready 里按 wall_width 建面板，
	# 先 add_child 再 setup 的话，幕墙会按默认 12m 建好，两侧各留 1.6m 的缝——
	# 玩家直接从缝里走进去，整个谜题就废了。
	var glass := GlassDoor.new()
	glass.name = "S23-GLASS-DOOR"
	glass.setup(15.2, 3.2, 0.0)
	add_child(glass)
	glass.position = Vector3(48.0, 0.0, 0.0)

	# 第二道门在门厅内，接近门道才会感应，外门的找把手流程照旧。
	var automatic := GlassDoor.new()
	automatic.name = "S23-AUTO-DOOR"
	automatic.setup(15.2, 3.2, 0.0, true)
	automatic.position = Vector3(50.45, 0.0, 0.0)
	add_child(automatic)

	# 会说话的牌子
	_add_board("S23-BOARD-A", "盲道只铺到这儿。", Vector3(8.0, 0.0, 3.20))
	_add_board("S23-BOARD-B", "无障碍坡道，已被占用。", Vector3(34.0, 0.0, 3.60))
	_add_board("S23-BOARD-C", "玻璃门常常没有警示条。", Vector3(42.0, 0.0, -3.40))

	# 出口：玻璃符号。它在门后，开门之前到不了。
	var exit := LevelExit.new()
	exit.name = "S23-EXIT"
	add_child(exit)
	exit.position = Vector3(52.0, 0.0, 0.0)
	exit.setup(8, &"pane", "玻璃门里面。")

	# 进门之后、走到出口之前，留一句话。
	# 位置是算过的：门在 48，出口在 52，这一句话落在 50——人已经进来了，
	# 玻璃这个谜题刚刚解开，情绪正好，说教感最低。
	var closing := Area3D.new()
	closing.name = "S23-CLOSING"
	closing.collision_layer = 0
	closing.collision_mask = 1
	closing.monitoring = true
	closing.monitorable = false
	var ccs := CollisionShape3D.new()
	var cshape := BoxShape3D.new()
	cshape.size = Vector3(1.6, 2.6, 6.0)
	ccs.shape = cshape
	closing.add_child(ccs)
	closing.position = Vector3(50.0, 1.2, 0.0)
	add_child(closing)
	closing.body_entered.connect(_on_closing_entered)

func _on_closing_entered(body: Node3D) -> void:
	if _closing_shown or not body.is_in_group("player"):
		return
	_closing_shown = true
	# 原句是"这一章里挡住你的东西，没有一样是故意的。但每一样，都真的挡住了一个人。"
	# 那是作者替玩家总结的主题句。删掉，换成走过门口时身体能感到的一件事。
	TlaEvents.story_line.emit("门开着。冷气从里面漫出来。", 3.6)
	await get_tree().create_timer(3.4).timeout
	TlaNotes.remember("商场那扇玻璃门，气从缝里出来，摸不着但感觉得到")

func _add_board(obj_name: String, text: String, pos: Vector3) -> void:
	var board := StreetProps.notice_board(obj_name, text)
	add_child(board)
	board.position = pos
	board.rotation_degrees.y = 90.0
