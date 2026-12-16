extends StaticBody3D
class_name ResonanceLock

# 共鸣锁：被声波直接敲中时开启对应的门。
# 1-1 谜题的第二环：玩家必须绕到棉墙另一侧、走到锁前敲它，门才开。
# 锁本体是金属，敲它有正常声呐反馈；它只响应"直接命中"，不被波纹扫到就算。

@export var lock_id: StringName = &"P1-LOCK"
var door: Node3D = null
# 前置条件：这扇门必须先被"导声"显影过一次，锁才会响应。
# 1-2 用它把链条锁死：不敲管子 → 门不显影 → 锁是睡着的 → 敲它只得到一句提示。
# 没有这条，玩家会直接走到锁前敲开，管子和薄壁全变成摆设。
@export var requires_conduction_first: bool = false
var gate_target: RevealTarget = null

# 序列锁：非空时，锁不再靠"敲自己"开启，而是监听一组带 bar_index 标记的声源，
# 要求玩家按指定顺序敲它们。1-3 用它做"由短到长"的三根金属条。
@export var sequence: Array[int] = []
@export var sequence_window: float = 4.0

var _opened: bool = false
var _dormant_warned: bool = false
var _seq_progress: int = 0
var _seq_last_msec: int = 0

func _ready() -> void:
	add_to_group("resonance_locks")
	TlaEvents.strike_hit.connect(_on_strike_hit)

# 玩家脚本用这个方法识别"可精确交互对象"：准星对准锁时改用命中点，
# 这样点地发波照常进行，同时主动敲锁仍能开门。
func on_probe_strike() -> void:
	_respond()

func _on_strike_hit(point: Vector3, _normal: Vector3, collider: Object, is_heavy: bool) -> void:
	if _opened:
		return

	# 序列模式：只认"敲到了哪根条"，不认距离
	if not sequence.is_empty():
		if collider != null and collider.has_meta("bar_index"):
			_advance_sequence(int(collider.get_meta("bar_index")))
		return

	# 两条路径：准星精确命中锁，或盲杖点地但人站在锁旁——
	# 点地盲杖不可能总对准前方，靠近即共振才符合直觉。重敲可放宽。
	if collider == self:
		_respond()
		return
	var reach := 2.6 if is_heavy else 2.0
	var flat_dist: float = Vector2(global_position.x - point.x, global_position.z - point.z).length()
	if flat_dist <= reach:
		_respond()

func _advance_sequence(index: int) -> void:
	if sequence.is_empty():
		return
	var now := Time.get_ticks_msec()
	# 超时则从头再来。窗口存在的意义：让"顺序"这件事有时间压力，
	# 而不是玩家可以慢慢试。
	var broken := false
	if _seq_progress > 0 and now - _seq_last_msec > int(sequence_window * 1000.0):
		broken = true
		_seq_progress = 0
	_seq_last_msec = now

	# 错序或超时后不要把这次输入吞掉：如果它正好是序列起点，
	# 就应该直接算作第 1 步。否则玩家敲完"错-对-对"永远开不了门，
	# 因为真正的第一步被当成重置的牺牲品了。
	if index != sequence[_seq_progress]:
		_seq_progress = 0
		if index == sequence[0]:
			_seq_progress = 1
			TlaEvents.lock_step.emit(1, sequence.size())
			TlaEvents.system_message.emit(
				"接上了。%d / %d" % [_seq_progress, sequence.size()], 10)
		else:
			TlaEvents.lock_failed.emit()
			TlaEvents.system_message.emit("断了。重来。", 10)
		return

	if broken:
		TlaEvents.lock_failed.emit()
		TlaEvents.system_message.emit("断了。重来。", 10)
	_seq_progress += 1
	if _seq_progress >= sequence.size():
		_open()
	else:
		TlaEvents.lock_step.emit(_seq_progress, sequence.size())
		TlaEvents.system_message.emit(
			"接上了。%d / %d" % [_seq_progress, sequence.size()], 10)

func _respond() -> void:
	if _opened:
		return
	if requires_conduction_first:
		var ready_to_open := gate_target != null and gate_target.ever_revealed
		if not ready_to_open:
			_warn_dormant()
			return
	_open()

# 睡着状态只提示一次，不要每次敲都刷屏
func _warn_dormant() -> void:
	if _dormant_warned:
		return
	_dormant_warned = true
	TlaEvents.system_message.emit("敲它没反应。得先让声音过去。", 12)

func _open() -> void:
	_opened = true
	if door != null:
		door.visible = false
		var body := door as StaticBody3D
		if body != null:
			for c in body.get_children():
				if c is CollisionShape3D:
					(c as CollisionShape3D).disabled = true
	if has_node("LockVisual"):
		var vis := get_node("LockVisual") as Node3D
		vis.scale = Vector3(1.6, 1.6, 1.6)
	TlaEvents.latch_operated.emit()
	TlaEvents.system_message.emit("门开了。", 14)
