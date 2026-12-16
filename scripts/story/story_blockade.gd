extends StructureBuilder
class_name StoryBlockade

# 特色关「围堵」— 人行道两边停满电动车，中间只剩一条缝。
#
# 取材：这是盲道占用里最典型、也最让人无语的一种。
# 不是"偶尔有人停一下"，是整条人行道被两排车夹成一条窄缝，
# 而且车是有主的——人就在旁边的店里。你不敲到车，没人会出来挪。
#
# 这一关没有谜题，也没有解谜技巧。它只要玩家做一件事：
# **用杖碰到那辆车，然后等。**
# 等的这几秒，就是现实里盲人站在人行道上等车主出来的时间。
#
# 出口标识：断线（gap）。

const PATH_START: float = 2.0
const PATH_END: float = 40.0
const BLOCK_X: float = 16.0

var _hinted: bool = false

func build() -> void:
	_add_structure("SBK-FLOOR", Vector3(20.5, -0.12, 0.0), Vector3(47.0, 0.24, 6.0), &"wood")
	_add_structure("SBK-WALL-N", Vector3(20.5, 1.6, 3.1), Vector3(47.0, 3.2, 0.2), &"wood")
	_add_structure("SBK-WALL-S", Vector3(20.5, 1.6, -3.1), Vector3(47.0, 3.2, 0.2), &"wood")
	_add_structure("SBK-WALL-W", Vector3(-3.1, 1.6, 0.0), Vector3(0.2, 3.2, 6.4), &"wood")
	_add_structure("SBK-WALL-E", Vector3(44.1, 1.6, 0.0), Vector3(0.2, 3.2, 6.4), &"wood")

	# 盲道：从起点一直铺到出口。它一直都在，只是被压住了。
	var path := StreetProps.tactile_strip_lit("SBK-BLIND-PATH",
		PATH_END - PATH_START, (PATH_START + PATH_END) * 0.5, 0.46)
	add_child(path)

	# 两排车：车头朝店里，车身横过来，把两侧各占掉一米半。
	# 每辆都歪一点——没有一排是整齐的，这正是真实的样子。
	var x := 6.0
	var idx := 0
	while x <= PATH_END - 1.0:
		_add_parked(x, -1.55, idx)
		_add_parked(x, 1.55, idx + 1)
		x += 2.35
		idx += 2

	# 唯一的门：一辆斜插在盲道正中的车。
	var blocker := BlockingScooter.new()
	blocker.name = "SBK-BLOCKER"
	add_child(blocker)
	blocker.position = Vector3(BLOCK_X, 0.0, 0.05)
	blocker.rotation_degrees.y = 12.0

	# 靠近时才给的提示。说早了没用，说晚了像在骂人。
	var warn := Area3D.new()
	warn.name = "SBK-WARN"
	warn.collision_layer = 0
	warn.collision_mask = 1
	warn.monitoring = true
	warn.monitorable = false
	var wcs := CollisionShape3D.new()
	var wshape := BoxShape3D.new()
	wshape.size = Vector3(5.0, 2.6, 5.0)
	wcs.shape = wshape
	warn.add_child(wcs)
	warn.position = Vector3(BLOCK_X - 5.0, 1.2, 0.0)
	add_child(warn)
	warn.body_entered.connect(_on_approach)

	# 现实里的牌子写"禁止停车"，而车就停在它下面。照原文写，不加工。
	var board := StreetProps.notice_board("SBK-BOARD", "禁止停车", 1.8)
	add_child(board)
	board.position = Vector3(4.0, 0.0, 2.55)
	board.rotation_degrees.y = 90.0

	var exit := LevelExit.new()
	exit.name = "SBK-EXIT"
	add_child(exit)
	exit.position = Vector3(42.0, 0.0, 0.0)
	exit.setup(102, &"gap", "盲道通了。", null)

# 一辆停着的车。车头朝 ±Z（垂直于人行道），车身沿 Z 撑开 1.8m。
func _add_parked(pos_x: float, pos_z: float, seed_index: int) -> void:
	var bike: StaticBody3D
	if seed_index % 3 == 0:
		bike = PropFactory.motorcycle("SBK-MOTO-%d" % seed_index)
	else:
		bike = PropFactory.ebike("SBK-EBIKE-%d" % seed_index)
	add_child(bike)
	bike.position = Vector3(pos_x, 0.0, pos_z)
	# 歪 8–20°：整齐的停车是效果图，歪的才是街面
	var tilt: float = 8.0 + float((seed_index * 7) % 13)
	bike.rotation_degrees.y = 90.0 + (tilt if pos_z > 0.0 else -tilt)
	bike.add_to_group("trippable")

func _on_approach(body: Node3D) -> void:
	if _hinted or not body.is_in_group("player"):
		return
	_hinted = true
	TlaEvents.story_line.emit("前面堵死了。盲道在那儿，但过不去。", 3.2)
	await get_tree().create_timer(3.0).timeout
	TlaEvents.system_message.emit("敲那辆车。它挡着你。", 10)
