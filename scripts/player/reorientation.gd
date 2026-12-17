extends Node
class_name Reorientation

enum Stage { CLEAR, UNCERTAIN, REVIEW }

const CUE_LIFETIME := 12.0
const CUE_DISTANCE := 7.0
const EVENT_DURATION := 26.0
const EVENT_DISTANCE := 13.0
const DETOUR_DURATION := 40.0
const DETOUR_DISTANCE := 21.0
const MEMORY_LIFETIME := 45.0
const MEMORY_DISTANCE := 15.0
const MIN_CONFIDENCE := 0.4
const SAMPLE_INTERVAL := 0.09
const TACTILE_CUES := {
	&"tactile_paving": "盲道的凸纹",
	&"tactile_edge": "盲道的边缘",
	&"edge": "手边的边缘",
	&"low_edge": "较低的边缘",
	&"drop": "脚下的落差",
	&"rise": "抬高的边缘",
	&"obstacle": "低处的障碍",
}

var _street: StreetPerception
var _read_landmark: Callable
var _stage := Stage.CLEAR
var _event_at := Vector3.ZERO
var _event_left := 0.0
var _detour := false
var _sample_left := 0.0
var _touch := {}
var _sound := {}
var _interaction := {}
var _memory := {}
var _review := ""
var _acknowledge_left := 0.0

func _ready() -> void:
	set_physics_process(is_instance_valid(_street))

func setup(street: StreetPerception, landmark_reader: Callable = Callable()) -> void:
	_street = street
	_read_landmark = landmark_reader
	_street.orientation_thought = guidance
	set_physics_process(true)

func disorient() -> bool:
	if not is_instance_valid(_street) or _street.interruption <= 0.0:
		return false
	return _begin(false)

func begin_detour() -> bool:
	return _begin(true)

func _begin(detour: bool) -> bool:
	if _stage != Stage.CLEAR or not is_instance_valid(_street) or not _street.input_available():
		return false
	_event_at = _street.player.global_position
	_detour = detour
	_event_left = DETOUR_DURATION if _detour else EVENT_DURATION
	_acknowledge_left = 0.0
	_interaction.clear()
	_memory.clear()
	_stage = Stage.UNCERTAIN
	if _read_landmark.is_valid():
		var known: Variant = _read_landmark.call()
		if known is Dictionary:
			record_recall(known)
		elif known is String and not known.is_empty():
			_memory = _record(known, 0.82)
	return true

func record_interaction(label: String, subject: StringName = &"", confidence: float = 0.9,
		fact: StringName = &"") -> void:
	if _stage == Stage.CLEAR or not _street.input_available() or label.is_empty():
		return
	_interaction = _record(label, confidence, subject, fact)
	_refresh_review()

func record_recall(memory: Dictionary) -> void:
	var label := String(memory.get("feature", ""))
	if _stage == Stage.CLEAR or label.is_empty() or not _street.input_available():
		return
	_memory = _record(label, float(memory.get("reliability", 0.6)),
		StringName(memory.get("id", "")), StringName(memory.get("fact", "")))
	_memory["at"] = memory.get("at", _memory["at"])
	# 按 F 重想一次，不会刷新上次实际摸认的时间。
	_memory["msec"] = int(memory.get("confirmed_msec", _memory["msec"]))
	_refresh_review()

func is_disoriented() -> bool:
	return _stage != Stage.CLEAR

func guidance() -> String:
	match _stage:
		Stage.UNCERTAIN:
			if not _detour:
				return "刚才被带偏了。按 V 重新确认朝向。"
			if _interaction.get("fact", &"") == &"blocked":
				return "告示说这里临时走不通。按 V 理一理附近的线索。"
			return "这条路临时走不通吗？按 V 理线索，F 回想。"
		Stage.REVIEW:
			return _review
	if _acknowledge_left > 0.0:
		return "理清了，接着找能走的路。" if _detour else "站稳了，继续走吧。"
	return ""

func _unhandled_input(event: InputEvent) -> void:
	if _stage == Stage.CLEAR or not is_instance_valid(_street):
		return
	var cancel := event.is_action_pressed("reposition_cancel", false, true)
	var reposition := event.is_action_pressed("reposition", false, true)
	if not (cancel or reposition):
		return
	if not _street.input_available() or _street.player.checklist_open() or _street.interruption > 0.0:
		return
	if cancel:
		_stage = Stage.UNCERTAIN if _stage == Stage.REVIEW else Stage.CLEAR
	elif _stage == Stage.UNCERTAIN:
		_stage = Stage.REVIEW
		_refresh_review()
	else:
		_stage = Stage.CLEAR
		_acknowledge_left = 1.8
	get_viewport().set_input_as_handled()

func _physics_process(delta: float) -> void:
	if not is_instance_valid(_street) or not is_instance_valid(_street.player):
		return
	_event_left = maxf(0.0, _event_left - delta)
	_acknowledge_left = maxf(0.0, _acknowledge_left - delta)
	var event_distance := DETOUR_DISTANCE if _detour else EVENT_DISTANCE
	if _stage != Stage.CLEAR and (_event_left <= 0.0
			or _street.player.global_position.distance_squared_to(_event_at) > event_distance * event_distance):
		# 玩家也能径直离开。提示不会拦住移动或把事件带去别的街区。
		_stage = Stage.CLEAR
	_sample_left -= delta
	if not _street.input_available():
		return
	_sample_evidence(_sample_left <= 0.0)

func _sample_evidence(sample_due: bool) -> void:
	var player := _street.player
	var touch := player.active_touch
	if is_instance_valid(touch) and is_instance_valid(touch.contact_body):
		var cue := String(TACTILE_CUES.get(touch.cue_kind, ""))
		if cue.is_empty() and touch.cue_kind == &"surface" and touch.contact_body.has_meta("material_id"):
			var id := StringName(touch.contact_body.get_meta("material_id"))
			var material := TlaConfig.get_material(id)
			cue = material.display_name if material != null and material.material_id == id else "脚下的地面"
		var subject := StringName(touch.contact_body.get_meta("orientation_subject", &""))
		var fact := StringName(touch.contact_body.get_meta("orientation_fact", &""))
		var named := String(touch.contact_body.get_meta("orientation_hint", ""))
		if not cue.is_empty() and not named.is_empty():
			cue = named
		# X 扫过地面分界的事件可能只有一帧，新线索立即记下。
		if not cue.is_empty() and (sample_due or cue != _touch.get("label", "") or subject != _touch.get("subject", &"")):
			_touch = _record(cue, 0.92 if not subject.is_empty() else 0.76, subject, fact)
	if not sample_due:
		return
	_sample_left = SAMPLE_INTERVAL
	var sound := _street.focused_sound_evidence()
	if not sound.is_empty():
		_sound = _record(sound, lerpf(0.79, 0.48, clampf(_street.noise, 0.0, 1.0)))
	_refresh_review()

func _refresh_review() -> void:
	if _stage == Stage.REVIEW:
		_review = _review_text()

func _record(label: String, confidence: float, subject: StringName = &"", fact: StringName = &"") -> Dictionary:
	return {"label": label, "at": _street.player.global_position, "msec": Time.get_ticks_msec(),
		"confidence": clampf(confidence, 0.0, 1.0), "subject": subject, "fact": fact}

func _cue_strength(cue: Dictionary, memory: bool = false) -> float:
	if cue.is_empty():
		return 0.0
	var max_age := MEMORY_LIFETIME if memory else CUE_LIFETIME
	var max_distance := MEMORY_DISTANCE if memory else CUE_DISTANCE
	var age := (Time.get_ticks_msec() - int(cue["msec"])) * 0.001
	var at: Vector3 = cue["at"]
	var distance := _street.player.global_position.distance_to(at)
	if age < 0.0 or age >= max_age or distance >= max_distance:
		return 0.0
	return float(cue["confidence"]) * (1.0 - 0.22 * age / max_age - 0.16 * distance / max_distance)

func _review_text() -> String:
	var cues: Array[Dictionary] = []
	var records: Array[Dictionary] = [_memory, _touch, _sound, _interaction]
	var prefixes := ["还记得", "刚触到", "刚听到", "刚确认"]
	for index in records.size():
		var cue := records[index]
		var strength := _cue_strength(cue, index == 0)
		if strength >= MIN_CONFIDENCE:
			cues.append({"record": cue, "text": prefixes[index] + String(cue["label"]), "strength": strength})
	var consistent := false
	var conflict := false
	for index in cues.size():
		var cue: Dictionary = cues[index]["record"]
		if StringName(cue["subject"]).is_empty() or StringName(cue["fact"]).is_empty():
			continue
		for other_index in range(index + 1, cues.size()):
			var other: Dictionary = cues[other_index]["record"]
			if cue["subject"] != other["subject"] or StringName(other["fact"]).is_empty():
				continue
			consistent = consistent or cue["fact"] == other["fact"]
			conflict = conflict or cue["fact"] != other["fact"]

	var dismiss := " · Shift+V 暂放"
	if TlaProgress.realism:
		var thought := "摸摸手边，听一听。" if _detour else "先站稳，摸摸手边，听一听。"
		if conflict:
			thought = "线索对不上，再摸认一次。"
		elif not cues.is_empty():
			cues.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["strength"] > b["strength"])
			thought = String(cues.front()["text"]) + "。"
		return thought + "\n选好朝向后按 V。" + dismiss
	var lines := PackedStringArray()
	for cue in cues:
		lines.append(cue["text"])
	var evidence := "暂时没有可靠线索。可以先摸边或听一听。" if lines.is_empty() else "，".join(lines) + "。"
	if conflict:
		evidence += "对同一处的线索有出入，再确认一下。"
	elif consistent:
		evidence += "对同一处的线索能对上。"
	return evidence + "\n自己转向确认，再按 V 继续。" + dismiss
