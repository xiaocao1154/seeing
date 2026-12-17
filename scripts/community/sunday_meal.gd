extends Node

# 「留个座」把楼上的敲管约定带进周日的长桌饭。
# 找人靠回敲、问志愿者或摸桌布。到桌边才可以入座，不要求耳朵跟拍。
const SHORT := preload("res://assets/audio/strike_wood_light_1.wav")
const LONG := preload("res://assets/audio/strike_wood_heavy_0.wav")
const TABLES := ["tea_window", "tea_books"]
const INTRO := "七楼婆婆约我吃饭。顺着凸条进物业厅，找系着两个布结的桌子。"

var target_id := ""
var recognized := false
var ending := ""
var knocks_heard := 0
var _level: LifeLevel
var _desks := {}
var _contact: CollisionObject3D
var _asked := false
var _entered := false
var _waiting := 0.0
var _echoes := 0
var _reply_wait := 0.0
var _my_beats := 0
var _other_checked := false
var _inside := false

func setup(level: LifeLevel, points: Dictionary, seat: int) -> void:
	_level = level
	target_id = TABLES[posmod(seat, TABLES.size())]
	for id in TABLES:
		var row: Dictionary = points[id]
		var size := Vector3(row.size[0], row.size[1], row.size[2])
		var at := NeighborhoodLayout.point(row.position, size.y * 0.5)
		var table := level._add_structure(row.label, at, size, &"wood")
		_desks[id] = table
		var detail := "两个布结" if id == target_id else "一个布结"
		level.register_landmark(table, StringName(id), row.label + "，" + detail, "物业聚餐厅")
		level.interaction(table, Vector3.UP * (size.y * 0.5), "摸认桌布", _visit.bind(id), 2.05)
		# 布结的位置与声音同侧。只有探到桌边才有触感，不能在门口直接识别。
		for i in range(2 if id == target_id else 1):
			var offset := Vector3(-signf(at.x - 37.0) * size.x * 0.47, size.y * 0.5, -0.12 + 0.24 * i)
			level._add_structure(row.label + "的布结", at + offset, Vector3(0.085, 0.068, 0.08), &"carpet")
	TlaEvents.strike_hit.connect(_hear_player)

func read_notice() -> void:
	_level.answer("物业厅。桌号贴在投影上，没法摸。桌布的结还在，门内也有人招呼。", 4.6)

func ask_host() -> void:
	var side := "左手边，靠窗" if target_id == "tea_window" else "右手边，挨着书架"
	_level.answer(("志愿者：背对门，沿脚下凸条走到横岔。往%s，桌沿有两个结。" % side)
		if _asked else "志愿者：她今天坐%s那桌。门口的字没法摸，我给两桌系了不同的结。" % side, 5.4)
	_asked = true
	_level.condition.confirm(0.66)

func thought() -> String:
	if recognized:
		if not _at_her_table():
			return "刚才摸到的两个布结，就是婆婆留给我的位子。"
		return "再轻敲一下。" if _my_beats == 1 else "轻敲两声换我出题，也可以直接坐下。"
	if not _inside:
		return INTRO
	if _other_checked:
		return "这边只有一个结。沿横着的凸条找另一桌。"
	if _asked:
		return "婆婆在靠窗那桌，摸认两个布结。" if target_id == "tea_window" else "婆婆在书架旁，摸认两个布结。"
	return "重敲一声，等她回两下。也能摸桌布，或问门边的人。"

func recall() -> String:
	if recognized and _at_her_table():
		return "轻敲两下，听她接下一拍。或按 E 坐下，趁热吃。"
	if _inside and not recognized:
		return thought() + " 她的桌上系了两个结。"
	return thought()

func update(delta: float, in_hall: bool) -> void:
	_inside = in_hall
	_waiting = maxf(0.0, _waiting - delta)
	if not in_hall:
		_echoes = 0
		_my_beats = 0
		return
	if not _entered:
		_entered = true
		_level.answer("“两短是我在，一长是你来了。” 婆婆还记得。重敲一声，听她回哪边。", 5.6)
	if not _at_her_table():
		_my_beats = 0
	if _echoes > 0:
		_reply_wait -= delta
		if _reply_wait <= 0.0:
			_echoes -= 1
			_reply_wait = 0.34
			_knock(false)
			if _echoes == 0:
				TlaEvents.tactile_feedback.emit("有张木桌回了两声。")

func feel(player: FirstPersonPlayer) -> void:
	var body := player.active_touch.contact_body
	if not Input.is_action_pressed("trail") or body == null:
		_contact = null
		return
	if _contact == body:
		return
	_contact = body
	for id in TABLES:
		if body == _desks[id]:
			_inspect(id)
			break

func _visit(id: String) -> void:
	if id == target_id and recognized:
		_finish("soup")
	else:
		_inspect(id)

func _inspect(id: String) -> void:
	if id != target_id:
		_other_checked = true
		_level.answer("这边只有一个布结。有人把椅子往里收了收，让我从桌边过去。")
		return
	recognized = true
	_echoes = 0
	_level.answer("两个布结。婆婆笑了：“今天你敲两下，我来接？” 也可以按 E 坐下。", 5.8)

func _at_her_table() -> bool:
	var table := _desks[target_id] as StaticBody3D
	var distance := _level.perception.player.global_position - table.global_position
	return absf(distance.x) < 1.95 and absf(distance.z) < 1.78

func _hear_player(_at: Vector3, _normal: Vector3, _body: Object, heavy: bool) -> void:
	if not _inside or _level.completed or not _level.perception.input_available():
		return
	if heavy:
		_my_beats = 0
		if _waiting <= 0.0:
			_waiting = 1.65
			_reply_wait = 0.64
			_echoes = 2
	elif recognized and _at_her_table():
		_my_beats += 1
		if _my_beats == 2:
			_finish("rhythm")

func _knock(long_note: bool) -> void:
	var table := _desks[target_id] as StaticBody3D
	knocks_heard += 1
	if DisplayServer.get_name() == "headless":
		return
	var hit := AudioStreamPlayer3D.new()
	hit.name = "TeaTableReply"
	hit.stream = LONG if long_note else SHORT
	hit.set_meta("orientation_hint", "桌边的回敲")
	hit.bus = AudioBus.BUS_WORLD
	hit.unit_size = 4.0
	hit.max_distance = 16.0
	hit.volume_db = -10.5
	table.add_child(hit)
	hit.position = Vector3.UP * 0.63
	hit.finished.connect(hit.queue_free)
	hit.play()

func _finish(choice: String) -> void:
	if not ending.is_empty():
		return
	ending = choice
	_echoes = 0
	if choice == "rhythm":
		# 两个实际敲击之间不计时。婆婆接的那一拍等杖声落下再响。
		var delay := get_tree().create_timer(0.53, false)
		delay.timeout.connect(_knock.bind(true))
		_level.finish_task("她接了一声长的。隔壁桌拿筷子跟上了拍子。")
	else:
		_level.finish_task("“先喝汤。” 她把碗推到我手边。胡椒放得比姐姐还多。")
