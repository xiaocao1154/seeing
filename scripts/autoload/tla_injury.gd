extends Node

# 真实模式 · 肢体受伤系统（头部 / 躯干 / 腿）
#
# 为什么只做三处，不做《暗区突围》那么细：
# 这一作的信息来源是耳朵，所以只有"影响感知"和"影响移动"的伤才有意义。
# 手臂受伤只会让操作变差，那是折磨玩家，不是表达。
#
#   · 头 —— 撞墙、被人流撞倒撞到头。
#           轻：头晕目眩（画面持续轻微摇摆，读数变难）
#           重：听力下降（声呐半径缩小 + 音量压低）。这是最狠的一条：
#               **你赖以生存的感官本身开始变钝。**
#   · 腿 —— 绊倒。走快了踢到隔离柱、井盖、路障锥。
#           伤到一定程度会跛行：速度下降、镜头一步一沉。
#   · 躯干 —— 只吸收一部分冲击，不会单独致残，是"缓冲"，也是重伤的预警。
#
# 全部只在真实模式下生效。普通模式一行都不走，手感完全不变。

signal states_changed()

const MAX_HP: float = 100.0
# 各部位的恢复速度（每秒）。真实模式下受伤不是永久的——
# 展台上没人愿意被一堵墙永久cheat，但"疼一会儿"必须真疼。
const REGEN_PER_SEC: float = 1.6
const REGEN_DELAY: float = 4.0

# 阈值：低于这里就出现对应症状
const DIZZY_AT: float = 72.0
const DEAF_AT: float = 55.0
const LIMP_AT: float = 65.0

var realism: bool = false
var head: float = MAX_HP
var torso: float = MAX_HP
var leg: float = MAX_HP

var _last_hit_msec: int = 0
var _dizzy_phase: float = 0.0

func _ready() -> void:
	set_process(true)

func reset() -> void:
	head = MAX_HP
	torso = MAX_HP
	leg = MAX_HP
	_last_hit_msec = 0
	states_changed.emit()

func set_realism(on: bool) -> void:
	realism = on
	if not on:
		reset()

# kind: "wall" | "trip" | "vehicle"
# strength: 冲击速度 (m/s) 或固定强度
func apply_impact(kind: String, strength: float) -> void:
	if not realism:
		return
	match kind:
		"wall":
			# 头占七成、躯干三成：撞墙主要是额头吃亏
			var dmg: float = clampf(strength * 2.2, 6.0, 26.0)
			head = maxf(0.0, head - dmg)
			torso = maxf(0.0, torso - dmg * 0.35)
		"trip":
			# 绊倒伤腿和躯干，头只在摔得狠时挨一下
			var dmg: float = clampf(strength * 1.6, 5.0, 20.0)
			leg = maxf(0.0, leg - dmg)
			torso = maxf(0.0, torso - dmg * 0.5)
			if strength > 4.5:
				head = maxf(0.0, head - dmg * 0.4)
		"vehicle":
			head = maxf(0.0, head - 45.0)
			torso = maxf(0.0, torso - 45.0)
			leg = maxf(0.0, leg - 30.0)
	_last_hit_msec = Time.get_ticks_msec()
	states_changed.emit()

func _process(delta: float) -> void:
	_dizzy_phase += delta
	if not realism:
		return
	if Time.get_ticks_msec() - _last_hit_msec < int(REGEN_DELAY * 1000.0):
		return
	var before := head + torso + leg
	head = minf(MAX_HP, head + REGEN_PER_SEC * delta)
	torso = minf(MAX_HP, torso + REGEN_PER_SEC * delta)
	leg = minf(MAX_HP, leg + REGEN_PER_SEC * delta)
	if absf(head + torso + leg - before) > 0.001:
		states_changed.emit()

# --- 派生状态 ---

func is_dizzy() -> bool:
	return realism and head < DIZZY_AT

# 头晕强度 0..1：用于相机摇摆幅度
func dizzy_amount() -> float:
	if not realism:
		return 0.0
	return clampf((DIZZY_AT - head) / DIZZY_AT, 0.0, 1.0)

# 听力系数 0.55..1.0：直接乘到声呐半径上。
# 掉到 55 以下开始衰减，越接近 0 越听不见——但不是完全听不见，
# 因为突然全聋会让人直接弃游，那不是我们要表达的东西。
func hearing_scale() -> float:
	if not realism or head >= DEAF_AT:
		return 1.0
	var t: float = clampf(head / DEAF_AT, 0.0, 1.0)
	return lerpf(0.55, 1.0, t)

# 跛行系数 0.6..1.0：乘到移动速度上
func limp_scale() -> float:
	if not realism or leg >= LIMP_AT:
		return 1.0
	var t: float = clampf(leg / LIMP_AT, 0.0, 1.0)
	return lerpf(0.6, 1.0, t)

func dizzy_phase() -> float:
	return _dizzy_phase

# 给 HUD 的一行摘要
func summary() -> String:
	return "HEAD %3d   TORSO %3d   LEG %3d" % [int(head), int(torso), int(leg)]
