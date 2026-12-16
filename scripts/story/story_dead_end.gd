extends StructureBuilder
class_name StoryDeadEnd

# 特色关「断头」— 盲道把你送到一根电线杆上，然后消失。
#
# 这是真实存在的施工与设计问题，不是夸张：
#   · 盲道在杆件、井盖、树池处不做绕行处理，直接把盲人导向障碍；
#   · 或者"断头"——铺到这里就没了，没有任何提示砖；
#   · 撞上之后，最常听到的一句话是"你怎么不看路啊"。
#
# 这一关只有一句台词是重点：
#   "你看了。你一直在看。只是你看的方式，别人听不见。"
#
# 它不解释、不说教。玩家自己撞上杆子的那一下，比任何文案都有用。
#
# 出口标识：断线（gap）。

const PATH_END: float = 30.0
# 杆子要贴着盲道尽头立，中间不留空档——留了空档就变成"盲道提前断了"，
# 而不是"盲道把你送到杆子上"。这两个意思差得很远。
const POLE_X: float = 30.3

var _phase: int = 0

func build() -> void:
	_add_structure("SDE-FLOOR", Vector3(22.5, -0.12, 0.0), Vector3(51.0, 0.24, 8.0), &"wood")
	_add_structure("SDE-WALL-N", Vector3(22.5, 1.6, 4.1), Vector3(51.0, 3.2, 0.2), &"wood")
	_add_structure("SDE-WALL-S", Vector3(22.5, 1.6, -4.1), Vector3(51.0, 3.2, 0.2), &"wood")
	_add_structure("SDE-WALL-BACK", Vector3(-3.1, 1.6, 0.0), Vector3(0.2, 3.2, 8.4), &"wood")
	_add_structure("SDE-WALL-FRONT", Vector3(48.1, 1.6, 0.0), Vector3(0.2, 3.2, 8.4), &"wood")

	# 盲道：从起点一直铺到电线杆脚下，中间不留空档。
	var path_len: float = POLE_X - 1.2
	var path := StreetProps.tactile_strip_lit("SDE-BLIND-PATH", path_len,
		1.0 + path_len * 0.5, 0.50)
	add_child(path)

	# 罪魁祸首：一根普通的电线杆，立在盲道正前方 1.2m 处。
	# 它没有任何错——错的是把它和盲道放在一起的那张图纸。
	var pole := StreetProps.utility_pole("SDE-POLE")
	add_child(pole)
	pole.position = Vector3(POLE_X, 0.0, 0.0)

	# 断头之后：一个垃圾桶、一堆纸箱。没有任何线再告诉你往哪走。
	var bin := PropFactory.bin("SDE-BIN")
	add_child(bin)
	bin.position = Vector3(35.5, 0.0, 1.9)

	var parcels := StreetProps.parcel_stack("SDE-PARCELS")
	add_child(parcels)
	parcels.position = Vector3(39.0, 0.0, -1.7)

	# 会说话的牌子。
	# 原来写的是"盲道断头，不是个例。"——那是作者替玩家把结论说完了。
	# 现实里立在这种位置的牌子写的永远是这一句；反讽靠事实，不靠点评。
	var board := StreetProps.notice_board("SDE-BOARD", "施工给您带来不便，敬请谅解", 2.0)
	add_child(board)
	board.position = Vector3(12.0, 0.0, 3.0)
	board.rotation_degrees.y = 90.0

	# 撞杆触发点：在杆前 1m。
	var area := Area3D.new()
	area.name = "SDE-HIT-TRIGGER"
	area.collision_layer = 0
	area.collision_mask = 1
	area.monitoring = true
	area.monitorable = false
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.0, 2.6, 2.4)
	cs.shape = shape
	area.add_child(cs)
	area.position = Vector3(POLE_X - 1.15, 1.2, 0.0)
	add_child(area)
	area.body_entered.connect(_on_hit_pole)

	var exit := LevelExit.new()
	exit.name = "SDE-EXIT"
	add_child(exit)
	exit.position = Vector3(44.0, 0.0, 0.0)
	exit.setup(101, &"gap", "盲道走到头。", null)

func _on_hit_pole(body: Node3D) -> void:
	if _phase != 0 or not body.is_in_group("player"):
		return
	_phase = 1
	var player := body as FirstPersonPlayer
	if player == null:
		return

	player.set_physics_process(false)
	player.react_camera_impact("wall", 0.75)
	TlaEvents.story_line.emit("盲道停了。它停在一根电线杆上。", 2.8)
	await get_tree().create_timer(1.5).timeout

	TlaEvents.story_line.emit("旁边有人说：你怎么不看路啊。", 3.2)
	await get_tree().create_timer(2.8).timeout

	TlaEvents.story_line.emit("你看了。你一直在看。只是你看的方式，别人听不见。", 4.6)
	await get_tree().create_timer(3.6).timeout

	# "剩下的路，没有线了"偏文学；"自己摸"是动作，玩家看得懂。
	TlaEvents.story_line.emit("剩下的路，你得自己摸。", 2.6)
	TlaNotes.remember("盲道不是没铺好，是它直接通到一根电线杆上")
	player.set_physics_process(true)
	_phase = 2
