extends Node3D

# 从真实主场景出生，用物理输入走完整关。只拦截结算后的自动换场。
const ORDER := [1, 2, 3, 4, 5, 100, 6, 101, 7, 8, 9, 102, 10, 11, 12, 13]
var _player: FirstPersonPlayer
var _wins: Array[int] = []
var _errors: Array[String] = []
var _line := ""
var _failed := 0
var _read_count := 0
var _bar_hits: Array[int] = []
var _conducted := false

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	# 正式主场景会写入续关与记忆，只允许使用隔离的测试存档。
	if not OS.get_user_data_dir().contains("legacy-v5-isolated"):
		push_error("请先把测试进程的 APPDATA 指到 .godot/legacy-v5-isolated，见 docs/V5_LEGACY_QA.md")
		get_tree().quit(2)
		return
	TlaEvents.level_completed.connect(func(id: int, _style: StringName) -> void: _wins.append(id))
	TlaEvents.player_died.connect(func(reason: String, kind: String) -> void: _errors.append(kind + reason))
	TlaEvents.story_line.connect(func(line: String, _time: float) -> void: _line = line)
	TlaEvents.strike_hit.connect(_on_hit)
	TlaEvents.conduction_finished.connect(func(_point: Vector3) -> void: _conducted = true)
	TlaEvents.touch_read_started.connect(func() -> void: _read_count += 1)
	var selected := OS.get_cmdline_user_args()
	print("测试存档 ", OS.get_user_data_dir())
	TlaProgress.realism = false
	var count := 0
	for id: int in ORDER:
		if not selected.is_empty() and not str(id) in selected:
			continue
		# 2-5 使用真实的续关入口，覆盖目标门牌可能出现的五个位置。
		var variants := Level25Builder.DOOR_X.size() if id == 10 else 1
		for slot in variants:
			count += 1
			# 未执行到本关完整验收（包括脚本报错）也要让测试失败。
			_failed += 1
			if id == 10:
				TlaProgress.resume_level = 10
				TlaProgress.street_seed = _layout_for_slot(slot)
			await _route(id, slot)
	# 命令行加速推进物理帧，退出前给独立音频线程留出回收时间。
	for i in 12:
		OS.delay_msec(20)
		await get_tree().process_frame
	print("旧关实走完成 %d 条路线，失败 %d 条" % [count, _failed])
	get_tree().quit(0 if _failed == 0 and count > 0 else 1)

func _layout_for_slot(slot: int) -> int:
	for value in range(1, 1025):
		if Level25Builder.make_layout(value).find(Level25Builder.TARGET) == slot:
			return value
	return 0

func _route(id: int, slot: int) -> void:
	_line = ""
	_wins.clear()
	_errors.clear()
	_read_count = 0
	_bar_hits.clear()
	_conducted = false
	TlaProgress.selected_level = id
	var main = preload("res://scenes/main.tscn").instantiate()
	add_child(main)
	TlaEvents.level_completed.disconnect(main._on_level_completed)
	TlaEvents.player_died.disconnect(main._on_player_died)
	_player = main._player
	print("开始 ", id, " 出生 ", _player.global_position)
	var shape := _player.get_node("CollisionShape3D") as CollisionShape3D
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape.shape
	query.transform = shape.global_transform.translated(Vector3.UP * 0.05)
	query.exclude = [_player.get_rid()]
	query.collision_mask = _player.collision_mask
	await get_tree().physics_frame
	var spawn_contacts := _player.get_world_3d().direct_space_state.intersect_shape(query)
	await _frames(15)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var route := _steps(id, slot)
	for step in route:
		if not _errors.is_empty() or not _wins.is_empty():
			break
		if step is int:
			await _frames(step)
		elif step.size() == 2:
			await _walk(Vector2(step[0], step[1]))
		else:
			await _action(step)
	# 2-3 的商场记忆在进门 3.4 秒后写入，保留原本关尾过渡的时间。
	await _frames(210 if id == 8 else 16)
	if _wins != [id]:
		_errors.append("未正确结算 " + str(_wins))
	if id in [1, 2, 4] and not _conducted:
		_errors.append("未触发导声")
	if id in [3, 5] and _bar_hits != [0, 1, 2]:
		_errors.append("顺序条敲击记录不符")
	if (id == 9 and _read_count < 2) or (id == 10 and _read_count == 0):
		_errors.append("未真正读到门牌")
	if id == 9 and _player.global_position.x < 48.0:
		_errors.append("没走进出口门就通关")
	if id == 100:
		var director := main.find_child("CutsceneDirector", true, false) as CutsceneDirector
		if director == null or director._phase != 4:
			_errors.append("盲道过场未完整播放")
	if id == 101:
		for child in main.get_children():
			if child is StoryDeadEnd and child._phase != 2:
				_errors.append("没有触发断头盲道事件")
	if id == 102:
		var scooter := main.find_child("SBK-BLOCKER", true, false) as BlockingScooter
		if scooter == null or not scooter._moved:
			_errors.append("挡路车未挪开")
	for hit in spawn_contacts:
		_errors.append("初始位置与 %s 重叠" % hit.collider.name)
	if not _errors.is_empty():
		print("失败 ", id, " ", _errors, " 停在 ", _player.global_position, " 最后心声 ", _line)
	else:
		_failed -= 1
		print("通过 ", id, " ", _player.global_position)
	main.queue_free()
	await main.tree_exited
	await get_tree().process_frame

# 两个数是水平目标坐标，单个数是等待帧数。交互给出按键及面向的位置，
# 敲击另带瞄准高度。途中不用传送，不关闭车辆、人群和门扇的碰撞。
func _steps(id: int, slot: int) -> Array:
	match id:
		1: return [[54,0],["敲",55,1.5,1.65],90,[57,0],[57,2.4],[60.6,2.4],[60.6,0],[62.6,0],["敲",63.4,0.85,1.1],60,[74.6,0]]
		2: return [[14,0],[16.5,1.7],["敲",16.5,3.2,1.2],90,[16.5,0],[17.7,0],["敲",18.4,1.2,1.1],60,[34.5,0]]
		3: return [[14,0],[14,-2],["敲",14,-3.2,0.3],[16,-2],["敲",16,-3.2,0.6],[18,-2],["敲",18,-3.2,0.9],[18,0],[30.5,0]]
		4: return [[20,-0.3],["敲",21,-2,1.2],90,[23.7,-1.1],["敲",24.5,-2,1.1],60,[24,0],[35,0]]
		5: return [[17,0],[17,-2.3],["敲",17,-3.5,0.25],[19.5,-2.3],["敲",19.5,-3.5,0.5],[22,-2.3],["敲",22,-3.5,0.8],[22,0],[35,0]]
		100: return [[41,0],[41,-1.75],[46,-1.75],[52,0],[71,0]]
		6: return [[7,0],[9,2],[15,2],[16,-2],[24,-2],[26,2],[51,2],[58,0]]
		101: return [[29.15,0],490,[29.15,-1.5],[32,-1.5],[44,0]]
		7: return [[13,0],70,[46,0]]
		8: return [[10,0],[16,-2.2],[36,-2.2],[40,0.75],[45,0.75],[47,0.95],["E",48,0.95],60,[49.4,0],[52,0]]
		9: return [[33,0],[33.18,1.55],["E",33.8,1.55],[33.18,2.45],[35.1,2.45],[33.18,2.45],[33.18,0],[45,0],[47.18,1.55],["E",47.8,1.55],[47.18,2.45],[49.35,2.45]]
		102: return [[14.5,0],["敲",16,0,1],120,[42,0]]
		10:
			var x: float = Level25Builder.DOOR_X[slot]
			return [[x+1.72,3.25],["E",x+1.72,4.7],[x,3.25],[x,6.25]]
		11: return [[6,0],[8,-1.55],[26,-1.55],[40.6,0],["E",41.1,1],200,[64.2,0],["E",64.2,1],[69.1,0],["E",70.3,0.1]]
		12: return [[19.9,-5],[20,-6.65],["E",20,-7.8],["E",20,-7.8],["E",20,-7.8],[20,-4],[37,-4.9],["E",37,-6.2],["E",37,-6.2],["E",37,-6.2],[45.9,-4],["E",47,-4]]
		13: return [[9.8,3.48],[14.8,3.48],[23.43,2.35],["E",24.6,2.35],[14.95,-3.56],[10.3,-3.56],[3.2,-0.49],["E",3.2,-1.5]]
	return []

func _walk(target: Vector2) -> void:
	var stalled := 0
	var start := _player.global_position
	Input.action_press("move_up")
	for tick in range(4000):
		var pos := _player.global_position
		if not _wins.is_empty() or not _errors.is_empty() or target.distance_to(Vector2(pos.x,pos.z)) < 0.13:
			break
		if _player.is_physics_processing():
			_player.rotation.y = atan2(pos.x - target.x, pos.z - target.y)
			if start.distance_to(pos) < 0.08:
				stalled += 1
			else:
				start = pos
				stalled = 0
		if stalled > 90 or tick == 3999:
			_errors.append("无法走向 " + str(target))
			for i in _player.get_slide_collision_count():
				_errors.append(str(_player.get_slide_collision(i).get_collider().name))
			break
		await get_tree().physics_frame
	Input.action_release("move_up")
	await _frames(10)

func _action(step: Array) -> void:
	var at := _player.global_position
	var target := Vector2(step[1], step[2])
	_player.rotation.y = atan2(at.x - target.x, at.z - target.y)
	var strike: bool = step[0] == "敲"
	if strike:
		_player._pitch = atan2(step[3] - _player.head_camera.global_position.y, target.distance_to(Vector2(at.x,at.z)))
		# 加速推进的物理帧不会缩短按键冷却，按真实时间等到可敲再发 J。
		var wait := _player._next_strike_msec - Time.get_ticks_msec()
		if wait > 0:
			OS.delay_msec(wait + 1)
	await _frames(6)
	var event := InputEventKey.new()
	event.keycode = KEY_J if strike else KEY_E
	event.physical_keycode = event.keycode
	event.pressed = true
	Input.parse_input_event(event)
	await _frames(2)
	var release := event.duplicate() as InputEventKey
	release.pressed = false
	Input.parse_input_event(release)
	if strike:
		_player._pitch = 0
	await _frames(10)

func _on_hit(_p: Vector3, _n: Vector3, collider: Object, _heavy: bool) -> void:
	if collider != null and collider.has_meta("bar_index"):
		_bar_hits.append(collider.get_meta("bar_index"))
	print("敲击 ", collider.name if collider else "未碰到")

func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
