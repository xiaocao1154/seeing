extends Node3D

# THE LAST AXIOM 入口：关卡 + 声呐 + 音频 + 低视力滤镜 + HUD。
# 关卡选择：-- --level=1|2|3|4|5|story（默认 1）
# 截图：-- --shot=<绝对路径> --view=initial|bell|foam1|pipe|reveal_before|reveal_after|sonar|exit|strike
# 默认启动路径完全不受影响。

var _player: FirstPersonPlayer
var _shot_path: String = ""
var _shot_view: String = "initial"
var _level_id: int = 1
var _transition: LevelTransition
var _pause_menu: PauseMenu
var _market_retry_pending := false
var _explicit_level := false
var _seed_override := 0

const STORY_LEVEL: int = 100
const DEAD_END_LEVEL: int = 101
const BLOCKADE_LEVEL: int = 102
const FINAL_LEVEL: int = 13
const HomewardLevel := preload("res://scripts/level_3_3_builder.gd")
const CommunityLevel := preload("res://scripts/community/neighborhood_level.gd")

# 每一关"今天要办的事"。一句话，事实，不喊口号。
# 它同时喂给 HUD 左上角（亮 8 秒）和 Tab 面板的「今天」栏。
const GOALS: Dictionary = {
	1: "下楼。电梯停了。",
	2: "楼道的石膏板后面，是配电间。",
	3: "敲管子。两短，一长。",
	4: "地下室积水了。找通到后院的那根。",
	5: "从后院那道小门出去。",
	6: "顺着盲道走。",
	7: "过马路。这个路口没有提示音。",
	8: "商场门口。一扇玻璃门。",
	9: "进站。找 3 号出口。",
	10: "五块门牌。找社区卫生服务中心。",
	11: "去社区卫生服务中心报到。",
	12: "给今晚的汤买豆腐和一份叶菜。",
	13: "归还邻居的饭盒。再顺着熟悉的路回家。",
	14: "带上资料，去社区健康中心办登记。",
	15: "照盲文清单买菜，带回家做汤。",
	16: "带上资料，绕开施工处去健康中心登记。",
	17: "去健康中心登记，买好晚饭的食材，然后回家。",
	18: "把饭盒送到小巷东口老周家的架子上。巷子还在施工。",
	19: "把饭盒送到老周家的架子上。巷子修好了，盲道和扶手都装上了。",
	20: "周日长桌饭。去物业厅找七楼婆婆，桌上系着两个布结。",
	21: "试试护身，探清脚下，再去院尾收衣服。按 F 回想。",
	22: "帮姐姐取袋子。找敲两下的摊，摸到两个布结才拿。按 F 回想。",
	STORY_LEVEL: "跟着这条线走。",
	DEAD_END_LEVEL: "盲道把你带到哪儿，你就走到哪儿。",
	BLOCKADE_LEVEL: "最后一段。过不去就敲那辆车。",
}

# 买齐晚饭的东西后，回程落在几个熟悉的日常声音上。
# 第一句是处境，第二句是证据，第三句回报第一幕 1-3 的那个敲管子的约定。
const ENDING_LINES: Array = [
	["豆腐和青菜都放好了。去把水烧上。", 4.2],
	["到家了。钥匙还在平时放的地方。", 3.8],
	["楼上敲了两下。你敲回去一下长的。", 3.6],
]

# 关卡之间的那句衔接。
#
# 这一作没有过场动画、没有旁白、没有加载画面。玩家从一个场景切到另一个场景时，
# 唯一能告诉他"你还在同一条路上"的就是这一句。
#
# 所以每句都必须干两件事：交代刚才那一步的结果，指出下一步往哪走。
# 不写感悟，不写"你终于明白了"——那是替玩家总结，他自己会总结。
#
# 键是**刚通关的那一关**，值是通往下一关的那句话。
const LEVEL_TRANSITIONS: Dictionary = {
	1: "门开了。楼道里的回声比刚才长——上面是空的。",
	2: "石膏板后面是配电间，不是出口。你退回来，往上。",
	3: "楼上敲回来一长。她听见了。你往下走。",
	4: "水到脚踝。门在后院。",
	5: "小门推开，风是横的。你第一次踩到街上。",
	100: "盲道还在往前。你跟着它走。",
	6: "第四次绕开。你不再数了。",
	101: "电线杆。你绕过去，手在杆子上停了一下。",
	7: "对面路缘。你摸到了。",
	8: "门里是商场的冷气。穿过去。",
	9: "3 号出口。往上。",
	102: "车挪开了。你听见它开走。",
	10: "这块牌子认得了。下次来，得自己赶上预约。",
	11: "出去时路过菜市场。今晚想吃点热的。",
	12: "食材买齐了。回家前，把洗干净的饭盒送还邻居。",
}

# 通关后重载同一个 main 场景，用静态变量把"下一关编号"带过去。
# 命令行参数在重载时不会变，不能在里面写死关卡。
static var _pending_level: int = -1

func _ready() -> void:
	_parse_args()
	if not _explicit_level and _shot_path.is_empty():
		TlaProgress.selected_level = _level_id
		TlaProgress.enter_level(_level_id)
	# 真实模式是"进关前决定的事"，进关时一次性应用，中途不切换。
	TlaInjury.set_realism(TlaProgress.realism and _level_id not in TlaProgress.PRACTICE_LEVELS)
	TlaEvents.level_completed.connect(_on_level_completed)
	TlaEvents.player_died.connect(_on_player_died)
	var player: FirstPersonPlayer = load("res://scenes/player.tscn").instantiate()
	add_child(player)
	_player = player

	var level := _make_level()
	add_child(level)
	level.build()
	var street: StreetPerception
	if level is Level25Builder:
		street = (level as Level25Builder).perception
	elif level is LifeLevel:
		street = (level as LifeLevel).perception

	var sonar := SonarSystem.new()
	sonar.street = street
	add_child(sonar)

	# 音频必须在 sonar 之后：AudioDirector 订阅的是同一条 strike_hit 信号，
	# 谁先连谁先收到，敲击音的"同帧"感依赖这个顺序。
	var audio := AudioDirector.new()
	audio.condition = player.condition
	add_child(audio)
	# 空间：整关的听感从这里定。
	# 楼道短而硬的反射、地下室潮湿的闷响、街上几乎没有反射——
	# 这是玩家判断"我在哪儿"最直接的线索，比任何 HUD 都准。
	audio.apply_space(AudioSpace.for_level(_level_id))

	# 低视力滤镜：layer 0，在 HUD（layer 1）之下，不会压暗文字
	var vision := VisionFilter.new()
	if street != null:
		vision.black_lift = Color(0.005, 0.005, 0.005, 1.0)
	add_child(vision)
	if TlaDeveloper.available():
		var developer := DeveloperView.new()
		developer.name = "DeveloperView"
		developer.setup(level, player, vision, sonar, street, _level_id, String(GOALS.get(_level_id, "")))
		add_child(developer)

	var hud := SystemHUD.new()
	hud.street_mode = street != null
	hud.show_goal_banner = not level is NeighborhoodLevel
	add_child(hud)
	if street != null:
		street.hud = hud
		street.audio = audio
		var probe := _player.get_node_or_null("HeadCamera/ProbeTool") as ProbeTool
		if probe != null:
			probe.use_grayscale()

	# 暂停菜单最后挂：layer 100，永远在最上面。
	_pause_menu = PauseMenu.new()
	_pause_menu.level_id = _level_id
	_pause_menu.name = "PauseMenu"
	add_child(_pause_menu)
	var touch := preload("res://scripts/ui/touch_controls.gd").new()
	touch.name = "TouchControls"
	add_child(touch)
	touch.setup(player, _level_id)

	# 过渡层：layer 50，在 HUD 之上、暂停菜单之下。
	# 进关时从黑场淡入——新场景的第一帧不该是"啪一下全亮"。
	_transition = LevelTransition.new()
	_transition.name = "LevelTransition"
	add_child(_transition)
	if not _shot_path.is_empty():
		# 截图模式不要黑场，否则拍到的是全黑
		_transition.clear_now()
	else:
		_transition.fade_in(0.9)

	# HUD 在自己 _ready 里连好信号，这里再发目标才有接收方。
	TlaEvents.goal_changed.emit(String(GOALS.get(_level_id, "")))

	_apply_view()
	if level is LifeLevel and _shot_view == "initial":
		_player.position = (level as LifeLevel).start
		if level is NeighborhoodLevel and level.layout.day.has("facing"):
			_player.rotation.y = deg_to_rad(level.layout.day.facing)
	if not _shot_path.is_empty():
		_run_screenshot()

func _make_level() -> StructureBuilder:
	if _level_id in TlaProgress.PRACTICE_LEVELS:
		return preload("res://scripts/community/practice_level.gd").new(_level_id)
	if TlaProgress.COMMUNITY_LEVELS.has(_level_id):
		return CommunityLevel.new(_level_id)
	match _level_id:
		2:
			return Level12Builder.new()
		3:
			return Level13Builder.new()
		4:
			return Level14Builder.new()
		5:
			return Level15Builder.new()
		6:
			return Level21Builder.new()
		7:
			return Level22Builder.new()
		8:
			return Level23Builder.new()
		9:
			return Level24Builder.new()
		10:
			var street_level := Level25Builder.new()
			street_level.layout_seed = _seed_override if _seed_override != 0 else maxi(1, TlaProgress.street_seed)
			return street_level
		11:
			return Level31Builder.new()
		12:
			return Level32Builder.new()
		13:
			return HomewardLevel.new()
		DEAD_END_LEVEL:
			return StoryDeadEnd.new()
		BLOCKADE_LEVEL:
			return StoryBlockade.new()
		STORY_LEVEL:
			return StoryBlindSidewalk.new()
		_:
			return Level11Builder.new()

func _parse_args() -> void:
	if _pending_level >= 0:
		_level_id = _pending_level
		_pending_level = -1
		return
	# 命令行优先级最高：截图、自动化测试和调试都靠它指定关卡。
	var explicit := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			_shot_path = arg.substr(7)
		elif arg.begins_with("--view="):
			_shot_view = arg.substr(7)
		elif arg.begins_with("--seed="):
			_seed_override = maxi(1, int(arg.substr(7)))
		elif arg.begins_with("--level="):
			var raw := arg.substr(8)
			if raw == "story":
				_level_id = STORY_LEVEL
			elif raw == "deadend":
				_level_id = DEAD_END_LEVEL
			elif raw == "blockade":
				_level_id = BLOCKADE_LEVEL
			else:
				_level_id = int(raw)
			explicit = true
	if explicit:
		_explicit_level = true
		return
	# 通关后自动进下一关，其次才是主菜单里选的关卡。
	if TlaProgress.selected_level > 0:
		_level_id = TlaProgress.selected_level

func _input(event: InputEvent) -> void:
	# 误按 M 不应丢失整段路程。保留旧快捷键，回车确认后再离开。
	if not _market_retry_pending and event.is_action_pressed("map") and _pause_menu.open():
		_pause_menu.focus_exit()
		get_viewport().set_input_as_handled()

func _on_level_completed(level_id: int, _style: StringName) -> void:
	# 通关时如果玩家正开着暂停菜单，必须先把 paused 放掉。
	# 否则重载后的新关卡会继承 paused=true，整个游戏定在第一帧——
	# 表现就是"进了下一关但什么都动不了"，而且按 ESC 也救不回来。
	if is_instance_valid(_pause_menu):
		_pause_menu.lock_for_transition()
	get_tree().paused = false
	if _player != null:
		_player.freeze()
	TlaProgress.mark_completed(level_id)
	TlaNotes.unlock_for_level(level_id)
	var next_day := TlaProgress.next_community(level_id)
	if next_day >= 0:
		# 在黑场前存好下一段，切到后台也能从对应的日程继续。
		TlaProgress.enter_level(next_day)
		await get_tree().create_timer(4.0).timeout
		if level_id == 17 or level_id == 19:
			var bridge := "姐姐洗碗，我把饭盒还给老周。去他家的巷子还在修。" if level_id == 17 else "回家时，楼上传来两声轻敲。婆婆说，明天长桌饭，给你留个座。"
			var bridge_time := 3.6
			if level_id == 17:
				var care := TlaProgress.market_care(17)
				if not care.is_empty():
					bridge = "爸爸把看诊的小票夹进账本，问这回要不要陪我。我说，去还饭盒这段我想自己走，到巷口再决定。" if int(care.get("fee", 0)) > 0 else "妈妈问我，今天还想一个人去吗？我说先还饭盒，到了巷口，要不要请人搭把手再想。"
					bridge_time = 6.0
			TlaEvents.story_line.emit(bridge, bridge_time)
			await get_tree().create_timer(bridge_time + 0.6).timeout
		_transition.fade_out(0.55)
		await get_tree().create_timer(0.65).timeout
		_pending_level = next_day
		get_tree().reload_current_scene()
		return
	if level_id in TlaProgress.COMMUNITY_LEVELS or level_id in TlaProgress.PRACTICE_LEVELS:
		if TlaProgress.resume_level == level_id or level_id in TlaProgress.COMMUNITY_LEVELS:
			TlaProgress.finish_route()
		await get_tree().create_timer(4.5).timeout
		if is_inside_tree():
			_transition.fade_out(0.65)
			await get_tree().create_timer(0.75).timeout
			get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
		return
	# 不再播 "SECTOR CLEARED. ROUTE RECORDED."——没人走完一段路会对自己这么说。
	# HUD 的「到了」那两个字就够了。
	if level_id == FINAL_LEVEL:
		TlaProgress.finish_route()
		await _play_ending()
		return
	var next := TlaProgress.next_level(level_id)
	if next < 0:
		# 轻量版最后一关：说清楚这是试玩版，别让玩家以为故事突然结束了
		if TlaProgress.is_lite():
			TlaProgress.finish_route()
			await get_tree().create_timer(1.2).timeout
			TlaEvents.story_line.emit("试玩到此为止。后面的路，在离线完整版里。", 5.0)
			await get_tree().create_timer(5.2).timeout
			get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
		return
	await _play_transition(level_id)
	_pending_level = next
	get_tree().reload_current_scene()

# 一关结束到下一关开始之间的那三秒。
#
# 时序不是随便排的：
#   0.0  通关音效（一声手拍在栏杆上）
#   0.7  台词淡入 —— 先让"到了"在 HUD 上停一下，两个东西同时出现会互相抢
#   2.2  画面开始黑下去 —— 台词在黑场之上，所以它还看得见
#   3.4  重载，新关从黑场淡入
# 总共三秒半。再长就变成"等加载"，再短玩家读不完那行字。
func _play_transition(level_id: int) -> void:
	var line: String = String(LEVEL_TRANSITIONS.get(level_id, ""))
	await get_tree().create_timer(0.7).timeout
	_transition.show_line(line, 0.35)
	await get_tree().create_timer(1.5).timeout
	_transition.fade_out(0.8)
	await get_tree().create_timer(1.2).timeout

# 第三幕：到家后用短字幕收尾。
func _play_ending() -> void:
	await get_tree().create_timer(2.6).timeout
	for item in ENDING_LINES:
		TlaEvents.story_line.emit(String(item[0]), float(item[1]))
		await get_tree().create_timer(float(item[1]) + 0.9).timeout
	await get_tree().create_timer(1.2).timeout
	# 走完最后一步才黑。前面三句都在亮着的时候说，
	# 说完再让画面沉下去——这个顺序本身就是"路走完了"。
	_transition.fade_out(1.4)
	await get_tree().create_timer(1.5).timeout
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

# 这一趟停下来，不走死亡流程。重新从当天入口出发，保留已记录的支出。
func fail_market_route() -> void:
	if _market_retry_pending or not _level_id in [15, 17]:
		return
	_market_retry_pending = true
	if is_instance_valid(_pause_menu):
		_pause_menu.lock_for_transition()
	get_tree().paused = false
	if is_instance_valid(_player):
		_player.freeze()
	var market := get_tree().get_first_node_in_group("life_levels") as LifeLevel
	if is_instance_valid(market):
		market.set_physics_process(false)
	await get_tree().create_timer(3.2).timeout
	if not is_inside_tree():
		return
	_transition.fade_out(0.35)
	await get_tree().create_timer(0.45).timeout
	if is_inside_tree():
		_pending_level = _level_id
		get_tree().reload_current_scene()

func _on_player_died(_reason: String, _kind: String) -> void:
	# 同上：死亡重载不能带着 paused=true 过去，否则新一局是死的。
	if is_instance_valid(_pause_menu):
		_pause_menu.lock_for_transition()
	get_tree().paused = false
	if _player != null:
		_player.freeze()
	# 死亡音效 2.4–2.6 秒，最后 0.7 秒让画面黑下去。
	# 不给"优雅的长淡出"——死是突然的，画面也该是突然没的。
	await get_tree().create_timer(1.9).timeout
	_transition.fade_out(0.7)
	await get_tree().create_timer(0.7).timeout
	if not _explicit_level:
		_pending_level = _level_id
	get_tree().reload_current_scene()

func _apply_view() -> void:
	if _player == null:
		return
	match _shot_view:
		"bell":
			# 正对 P1-CHIME，距离 3.5m，平视命中金属铃。
			_player.position = Vector3(13.5, 0.1, 0.0)
			_player.rotation.y = deg_to_rad(-90.0)
		"foam1", "foam":
			# 站在棉地板上（x 58.0..59.5），正对 W-FOAM。
			# 这一敲应该什么都没有：无波、无回波、杆子熄灭，只留一道湮灭痕。
			_player.position = Vector3(58.2, 0.1, 0.0)
			_player.rotation.y = deg_to_rad(-90.0)
			_player.head_camera.rotation.x = deg_to_rad(-40.0)
		"pipe":
			# 站在管口前 2m 平视：管心 y=1.65=眼高，准星正对管身。
			_player.position = Vector3(53.0, 0.1, 0.0)
			_player.rotation.y = deg_to_rad(-90.0)
			_player.head_camera.rotation.x = 0.0
		"reveal_before", "reveal_after", "sonar":
			# 出生点正对 2m 外的近柱，轻敲必有反馈。
			_player.position = Vector3(0.0, 0.1, 0.0)
			_player.rotation.y = deg_to_rad(-90.0)
			if _shot_view == "sonar":
				_player.head_camera.rotation.x = deg_to_rad(-20.0)
		"lock":
			# 站在共鸣锁旁 1.5m：盲杖点地即可共振开锁，不要求准星对准。
			_player.position = Vector3(61.9, 0.1, 0.0)
			_player.rotation.y = deg_to_rad(-90.0)
			_player.head_camera.rotation.x = 0.0
		"exit":
			_player.position = Vector3(72.5, 0.1, 0.0)
			_player.rotation.y = deg_to_rad(-90.0)
		"props":
			# 剧情关摩托车群：站在车缝后方，正对侧面轮廓最清楚的角度
			_player.position = Vector3(23.0, 0.1, 2.1)
			_player.rotation.y = deg_to_rad(-90.0)
			_player.head_camera.rotation.x = deg_to_rad(-6.0)
		"sign":
			# 禁停牌正面
			_player.position = Vector3(39.3, 0.1, 0.0)
			_player.rotation.y = deg_to_rad(-90.0)
			_player.head_camera.rotation.x = deg_to_rad(4.0)
		"heavy":
			# 出生点（金属板）重敲：俯视 30°，让近场 2.2m 盲区进入画面
			_player.position = Vector3(0.0, 0.1, 0.0)
			_player.rotation.y = deg_to_rad(-90.0)
			_player.head_camera.rotation.x = deg_to_rad(-30.0)
		"tapnear":
			# 与 heavy 同机位、同俯角的轻敲：一对一对照"近场清不清晰"
			_player.position = Vector3(0.0, 0.1, 0.0)
			_player.rotation.y = deg_to_rad(-90.0)
			_player.head_camera.rotation.x = deg_to_rad(-30.0)
		"water":
			# S1-02 四条材质带的水带（x 40.5..43）：验证水与木的环形态能否区分
			_player.position = Vector3(41.75, 0.1, 0.0)
			_player.rotation.y = deg_to_rad(-90.0)
			_player.head_camera.rotation.x = deg_to_rad(-38.0)
		"l12":
			# 1-2 主厅：正对薄壁与共鸣锁，用来验"重敲穿薄壁"
			_player.position = Vector3(16.0, 0.1, 0.0)
			_player.rotation.y = deg_to_rad(-90.0)
			_player.head_camera.rotation.x = deg_to_rad(-10.0)
		"carpet":
			# 出生点前方 4.2m 的地毯块：同样轻敲，波应缩到脚下。
			# 俯角压到 45° 才能把 1.28m 的环收进画面——环小到需要低头看，正是教学重点。
			_player.position = Vector3(4.2, 0.1, 0.0)
			_player.rotation.y = deg_to_rad(-90.0)
			_player.head_camera.rotation.x = deg_to_rad(-45.0)
		"l21":
			# 2-1：站在盲道上看第一处占用（共享单车堆，x=12）
			_player.position = Vector3(8.0, 0.1, 0.0)
			_player.rotation.y = deg_to_rad(-90.0)
			_player.head_camera.rotation.x = deg_to_rad(-8.0)
		"l22":
			# 2-2：站在路缘看整条斑马线和四条车道
			_player.position = Vector3(13.0, 0.1, 0.0)
			_player.rotation.y = deg_to_rad(-90.0)
			_player.head_camera.rotation.x = deg_to_rad(-4.0)
		"l23":
			# 2-3：站在隔离柱前看玻璃幕墙——这一张应该几乎什么都没有
			_player.position = Vector3(41.0, 0.1, 0.0)
			_player.rotation.y = deg_to_rad(-90.0)
			_player.head_camera.rotation.x = deg_to_rad(-2.0)
		"deadend":
			# 断头关：站在盲道尽头前 6m，重敲把电线杆和盲道末段一起扫出来
			_player.position = Vector3(24.0, 0.1, 0.0)
			_player.rotation.y = deg_to_rad(-90.0)
			_player.head_camera.rotation.x = deg_to_rad(-13.0)
		"l24":
			# 2-4：站在站台中部，正对两个门洞的方向
			_player.position = Vector3(26.0, 0.1, 0.0)
			_player.rotation.y = deg_to_rad(-90.0)
			_player.head_camera.rotation.x = deg_to_rad(-8.0)
		"l25":
			# 站在盲道边向前敲，拍到附近的门和墙面。
			_player.position = Vector3(3.0, 0.1, 2.65)
			_player.rotation.y = deg_to_rad(-126.0)
			_player.head_camera.rotation.x = deg_to_rad(-10.0)
		"l31":
			_player.position = Vector3(39.25, 0.10, -0.2)
			_player.rotation.y = deg_to_rad(-126.0)
			_player.head_camera.rotation.x = deg_to_rad(-7.0)
		"l32":
			_player.position = Vector3(14.1, 0.10, 2.65)
			_player.rotation.y = deg_to_rad(-128.0)
			_player.head_camera.rotation.x = deg_to_rad(-13.0)
		"blockade":
			# 围堵关：车斜插在盲道正中（BLOCK_X=16），站在它前面 5m 正对。
			# 路宽只有 1.3m，两侧停满车——这个机位就是为了让那条缝显出来。
			_player.position = Vector3(11.0, 0.1, 0.0)
			_player.rotation.y = deg_to_rad(-90.0)
			_player.head_camera.rotation.x = deg_to_rad(-6.0)
		"sidewalk":
			# 盲道剧情关：站在盲道起点，看那条唯一常亮的路往前延伸
			_player.position = Vector3(6.0, 0.1, 0.0)
			_player.rotation.y = deg_to_rad(-90.0)
			_player.head_camera.rotation.x = deg_to_rad(-12.0)
		_:
			# 出生点默认视角。
			_player.position = Vector3(1.0, 0.1, Level25Builder.TACTILE_Z) if _level_id == 10 else Vector3(0.0, 0.1, 0.0)
			_player.rotation.y = deg_to_rad(-90.0)

func _run_screenshot() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("截图模式需要真实窗口渲染，不能用 --headless（dummy 后端抓到空图）")
		get_tree().quit(1)
		return
	var base_dir := _shot_path.get_base_dir()
	if not base_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(base_dir)
	# 等画面稳定：探测杆、HUD 打字机已出字。
	await get_tree().create_timer(2.0).timeout
	match _shot_view:
		"bell", "metal":
			_player.perform_strike(false)
			await get_tree().create_timer(0.9).timeout
		"foam1", "foam":
			_player.perform_strike(true)
			await get_tree().create_timer(0.4).timeout
		"pipe":
			_player.perform_strike(false)
			# 管长 7m / 10m/s = 0.7s；1.3s 时远端脉冲已展开、出口显影。
			await get_tree().create_timer(1.3).timeout
		"reveal_after":
			_player.perform_strike(false)
			await get_tree().create_timer(0.6).timeout
		"lock":
			_player.perform_strike(true)
			await get_tree().create_timer(1.2).timeout
		"sonar":
			_player.perform_strike(false)
			await get_tree().create_timer(0.7).timeout
		"strike":
			_player.perform_strike(false)
			await get_tree().create_timer(0.04).timeout
		"heavy":
			_player.perform_strike(true)
			await get_tree().create_timer(0.45).timeout
		"tapnear":
			_player.perform_strike(false)
			await get_tree().create_timer(0.45).timeout
		"water":
			_player.perform_strike(false)
			await get_tree().create_timer(0.55).timeout
		"l12":
			# 重敲：穿薄壁看到门轮廓
			_player.perform_strike(true)
			await get_tree().create_timer(0.75).timeout
		"carpet":
			_player.perform_strike(false)
			await get_tree().create_timer(0.55).timeout
		"l21":
			_player.perform_strike(false)
			await get_tree().create_timer(0.85).timeout
		"l22":
			# 重敲 7m 半径：刚好把车道上的车扫进来，验证"移动目标也能被显影"
			_player.perform_strike(true)
			await get_tree().create_timer(1.05).timeout
		"l23":
			# 轻敲玻璃幕墙：预期是什么都不亮。这张图就是"空"的证据。
			_player.perform_strike(false)
			await get_tree().create_timer(0.7).timeout
		"deadend":
			_player.perform_strike(true)
			# 波前速度 4.5m/s，要等 1.7s 才能推到 7m 外——截图等 0.9s 只能拍到 4m。
			await get_tree().create_timer(1.7).timeout
		"l24":
			_player.perform_strike(true)
			await get_tree().create_timer(1.4).timeout
		"props", "sign":
			# 剧情物件默认全黑，截图前强制显影——和过场导演做的事一样
			var group_name := "story_bikes" if _shot_view == "props" else "story_sign"
			for n in get_tree().get_nodes_in_group(group_name):
				var r := n.get_node_or_null("RevealTarget") as RevealTarget
				if r != null:
					r.trigger(1.0)
			await get_tree().create_timer(0.35).timeout
		"l25":
			# 门牌关：重敲，让一排门柱的轮廓连起来
			_player.perform_strike(true)
			await get_tree().create_timer(1.3).timeout
		"l31", "l32":
			_player.perform_strike(true)
			await get_tree().create_timer(0.85).timeout
		"blockade":
			# 围堵关：重敲，把两侧停满的车和中间那辆堵路的都扫出来
			_player.perform_strike(true)
			await get_tree().create_timer(1.5).timeout
		"sidewalk":
			# 盲道剧情关：不敲。这是唯一有常亮视觉元素的一关，
			# 拍的就是"盲道自己亮着"这件事本身。
			await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	var err := image.save_png(_shot_path)
	if err == OK:
		print("[SHOT] saved: %s" % _absolute_path(_shot_path))
	else:
		push_error("截图保存失败：%s（err=%d）" % [_shot_path, err])
	get_tree().quit(0 if err == OK else 1)

func _absolute_path(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	return path
