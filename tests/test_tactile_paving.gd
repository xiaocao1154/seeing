extends Node3D

var _player: FirstPersonPlayer
var _notes: Array[Dictionary] = []
var _strikes := 0
var _passed := 0
var _failed := 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	TlaEvents.tactile_feedback.connect(_record_contact)
	TlaEvents.strike_hit.connect(func(_at, _normal, _object, _heavy) -> void: _strikes += 1)
	await _check_level(Level21Builder.new(), "2-1", "S21-BLIND-PATH", 0.0, 0.62, -1.8)
	await _check_level(Level25Builder.new(), "2-5", "S25-FLOOR", Level25Builder.TACTILE_Z, 3.71, 1.8)
	_expect(_strikes == 0, "扫探过程没有发出轻敲、重敲或声呐显形事件")
	print("盲道扫探检查通过 %d 项，失败 %d 项" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _check_level(level: StructureBuilder, code: String, paving_contact: String,
		center: float, edge: float, off: float) -> void:
	_player = (load("res://scenes/player.tscn") as PackedScene).instantiate() as FirstPersonPlayer
	add_child(_player)
	add_child(level)
	level.build()

	await _sweep_at(center, 14)
	var on_note := _first_note("盲道的凸纹")
	_expect(not on_note.is_empty() and on_note.get("body") == paving_contact,
		"%s 杖尖接触盲道后给出凸纹提示" % code)
	_expect(not on_note.is_empty() and float(on_note.get("distance")) <= ActiveTouch.SWEEP_REACH + 0.15,
		"%s 记录的触点仍在盲杖够得到的范围内" % code)

	await _sweep_at(off, 14)
	_expect(not _first_note("木材").is_empty() and _first_note("盲道").is_empty(),
		"%s 盲道外只能扫到普通地面" % code)

	await _sweep_at(edge, 84)
	_expect(not _first_note("盲道边缘").is_empty(), "%s 杖尖实际跨过边缘后才报告边缘" % code)
	_expect(_player.active_touch.contact_body == null and is_inf(_player.active_touch.contact_point.x),
		"%s 松开 X 时清除触点" % code)

	level.queue_free()
	await level.tree_exited
	_player.queue_free()
	await _player.tree_exited
	await get_tree().process_frame

func _sweep_at(z: float, count: int) -> void:
	_player.global_position = Vector3(3.0, 0.12, z)
	_player.velocity = Vector3.ZERO
	_player.rotation.y = -PI * 0.5
	await _frames(14)
	_notes.clear()
	Input.action_press("sweep")
	await _frames(count)
	Input.action_release("sweep")
	await _frames(3)

func _frames(count: int) -> void:
	for i in range(count):
		await get_tree().physics_frame

func _record_contact(line: String) -> void:
	var contact := _player.active_touch
	if contact.contact_body != null:
		_notes.append({
			"line": line,
			"body": str(contact.contact_body.name),
			"distance": _player.global_position.distance_to(contact.contact_point),
		})

func _first_note(fragment: String) -> Dictionary:
	for note in _notes:
		if String(note["line"]).contains(fragment):
			return note
	return {}

func _expect(ok: bool, detail: String) -> void:
	if ok:
		_passed += 1
		print("通过：", detail)
	else:
		_failed += 1
		push_error("失败：" + detail)
