extends StructureBuilder
class_name StoryBlindSidewalk

# 特色关「盲道」— 唯一一条**有直接轮廓**的关卡。
#
# 用户要求："关卡有直接的轮廓，是一条盲道，这是一个固定剧情的关卡。"
# 所以盲道砖常亮（全工程唯一不依赖声呐的几何），它本身就是路线提示：
# 不用找路、不用解谜，只要顺着这条线往前走。剧情才是这一关的内容。
#
# 剧情顺序（CutsceneDirector 严格执行）：
#   盲道直行 → 被摩托车撞晕 → 第三视角看见满路摩托车
#   → 被人搀扶继续走 → 撞上"不要把电动车停在盲道上"的牌子 → 彻底怒了

const PATH_END: float = 72.0

func build() -> void:
	# 一条直路 + 两侧矮墙。宽度比走廊宽，让摩托车群有摆放空间。
	_add_structure("STORY-FLOOR", Vector3(PATH_END * 0.5, -0.12, 0.0),
		Vector3(PATH_END + 8.0, 0.24, 6.4), &"wood")
	_add_structure("STORY-WALL-N", Vector3(PATH_END * 0.5, H * 0.5, 3.2),
		Vector3(PATH_END + 8.0, H, 0.2), &"wood")
	_add_structure("STORY-WALL-S", Vector3(PATH_END * 0.5, H * 0.5, -3.2),
		Vector3(PATH_END + 8.0, H, 0.2), &"wood")

	# 盲道砖：常亮。把 RevealTarget 摘掉，线框直接给一个低亮度，
	# 这样"轮廓"一直在，但也不会亮到抢走声呐波纹的注意力。
	var path := PropFactory.tactile_strip("STORY-BLIND-PATH", PATH_END - 2.0, PATH_END * 0.5)
	add_child(path)
	var reveal := path.get_node_or_null("RevealTarget") as RevealTarget
	if reveal != null:
		path.remove_child(reveal)
		reveal.queue_free()
	var lines: MeshInstance3D = path.get_node("PropLines") as MeshInstance3D
	if lines != null:
		var mat := lines.material_override as StandardMaterial3D
		if mat != null:
			mat.albedo_color = TlaConfig.visual.wire_hidden.lerp(
				TlaConfig.visual.wire_lit, 0.45)
	path.add_to_group("story_blind_path")

	# 街道参照物：让"盲道"读起来像盲道，而不是一条空走廊
	for i in range(8):
		var x := 5.0 + float(i) * 9.0
		_add_structure("STORY-POST-N-%d" % i, Vector3(x, 1.5, 2.85),
			Vector3(0.12, 3.0, 0.12), &"metal")
		if i % 2 == 0:
			_add_structure("STORY-POST-S-%d" % i, Vector3(x + 4.0, 1.5, -2.85),
				Vector3(0.12, 3.0, 0.12), &"metal")
	var bin := PropFactory.bin("STORY-BIN")
	add_child(bin)
	bin.position = Vector3(8.0, 0.0, -2.3)
	var hydrant := PropFactory.hydrant("STORY-HYDRANT")
	add_child(hydrant)
	hydrant.position = Vector3(14.0, 0.0, 2.3)

	# 摩托车群：第一人称时全是黑的。被撞倒、切第三视角的瞬间强制显影。
	# z 交错摆放，中间留一条缝——搀扶者能带着玩家从车缝里穿过去。
	var offsets: Array[float] = [-1.15, -0.65, 0.90, 1.35, -1.30, 0.75, -0.60, 1.10]
	for i in range(offsets.size()):
		var bike := PropFactory.motorcycle("STORY-BIKE-%d" % i)
		add_child(bike)
		bike.position = Vector3(20.5 + float(i) * 1.45, 0.0, offsets[i])
		bike.rotation_degrees.y = 0.0 if i % 2 == 0 else 180.0
		bike.add_to_group("story_bikes")
	# 一辆电动车混在里面，为后面的禁停牌埋伏笔
	var ebike := PropFactory.ebike("STORY-EBIKE")
	add_child(ebike)
	ebike.position = Vector3(29.0, 0.0, -1.0)
	ebike.add_to_group("story_bikes")

	# 禁停牌：横跨盲道。牌子本体转 90° 让牌面正对来路，
	# Label3D 再转 -180°（合计 -90°）使中文正面朝向 -X。
	var sign := PropFactory.sign("STORY-SIGN", "不要把电动车停在盲道上", -180.0)
	add_child(sign)
	sign.position = Vector3(42.5, 0.0, 0.0)
	sign.rotation_degrees.y = 90.0
	sign.add_to_group("story_sign")

	# 后段隐藏危险：盲道边上少了一块井盖。不在路径上，但偏一步就没了。
	var late_hole := Hazard.new()
	late_hole.name = "STORY-OPEN-MANHOLE"
	late_hole.style = &"open_manhole"
	late_hole.death_reason = "盲道边上少了一块盖子。"
	add_child(late_hole)
	late_hole.position = Vector3(56.0, 0.0, 1.5)

	# 过场导演
	var director := CutsceneDirector.new()
	director.name = "CutsceneDirector"
	add_child(director)

	# 出口：箭头符号，和前面的几何符号都不同
	var exit := LevelExit.new()
	exit.name = "STORY-EXIT"
	add_child(exit)
	exit.position = Vector3(PATH_END - 1.0, 0.0, 0.0)
	# 100 = main.gd 的 STORY_LEVEL。剧情关是终点，通关后不自动进下一关。
	exit.setup(100, &"arrow", "盲道走到头。", null)
