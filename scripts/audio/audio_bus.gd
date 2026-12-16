extends RefCounted
class_name AudioBus

# 音频总线：把"干声"变成"在空间里的声音"。
#
# 之前所有 AudioStreamPlayer 都直连 Master。这意味着玩家听到的每一下敲击都是
# 零反射、零衰减、零空间特征的——就像把耳朵贴在振动的物体上。真实世界不是这样：
# 你敲一下盲杖，声音先到耳朵（直达声），然后从两侧墙面、地面、天花板依次回来
# （早期反射），最后糊成一片尾巴（混响）。这三段结构就是"空间感"。
#
# 总线拓扑：
#
#   Ambience ──┐
#   SFX ───────┼──→ Reverb ──→ Master
#   World ─────┘        ↑
#                       └─ 早期反射由 predelay 造，尾巴由 room_size/damping 造
#
# SFX 和 World 都送进 Reverb，但 Reverb 的 dry 保持 1.0、wet 由空间档案控制。
# 这样楼道里 wet=0.24（听得见墙），街上 wet=0.05（声音跑掉了）——
# 同一根盲杖，两个世界。

const BUS_SFX: StringName = &"SFX"
const BUS_WORLD: StringName = &"World"
const BUS_AMB: StringName = &"Ambience"
const BUS_VERB: StringName = &"Reverb"

static var _built: bool = false
static var _reverb: AudioEffectReverb = null
static var _tone: AudioEffectLowPassFilter = null
static var _current: StringName = &""

# 建总线。幂等——重复调用只更新参数，不重复添加效果器。
# 必须在任何 AudioStreamPlayer 播放之前调用，否则 player 会先绑到 Master 上。
static func build() -> void:
	if _built:
		return
	_built = true

	# Godot 只会把发送混入左侧（较小索引）的总线。先建混响，子总线才会真正经过它。
	var verb_idx := _make_bus(BUS_VERB, &"Master")
	_make_bus(BUS_AMB, BUS_VERB)
	_make_bus(BUS_SFX, BUS_VERB)
	_make_bus(BUS_WORLD, BUS_VERB)

	# Reverb 总线上挂两个效果器，顺序有意义：
	# 先混响（把直达声扩散成空间），再低通（模拟空间的空气吸收）。
	# 反过来就成了"先压暗再扩散"，高频没了就没有方向感，听起来像隔着一层棉被。
	_reverb = AudioEffectReverb.new()
	_reverb.room_size = 0.34
	_reverb.damping = 0.42
	_reverb.spread = 0.72
	_reverb.hipass = 0.06
	_reverb.dry = 1.0
	_reverb.wet = 0.24
	_reverb.predelay_msec = 8.0
	_reverb.predelay_feedback = 0.18
	AudioServer.add_bus_effect(verb_idx, _reverb, 0)

	_tone = AudioEffectLowPassFilter.new()
	_tone.cutoff_hz = 16000.0
	_tone.resonance = 0.12
	AudioServer.add_bus_effect(verb_idx, _tone, 1)

	# Master 限幅：混响叠上去之后峰值很容易冲过 0 dB。
	# 展台上是外放音箱，爆音会直接毁掉体验，而且"爆了"这件事玩家会记很久。
	var master_idx := AudioServer.get_bus_index(&"Master")
	if master_idx >= 0 and AudioServer.get_bus_effect_count(master_idx) == 0:
		var limiter := AudioEffectLimiter.new()
		limiter.ceiling_db = -0.6
		limiter.threshold_db = -1.2
		limiter.soft_clip_db = 1.5
		limiter.soft_clip_ratio = 4.0
		AudioServer.add_bus_effect(master_idx, limiter, 0)

	# 底噪总线压一点高频：真实的环境底噪不会是"咝咝"的白噪，是被墙体过滤过的。
	var amb_idx := AudioServer.get_bus_index(BUS_AMB)
	if amb_idx >= 0:
		var amb_eq := AudioEffectEQ6.new()
		amb_eq.set_band_gain_db(0, -2.0)   # 低频留
		amb_eq.set_band_gain_db(4, -6.0)   # 2kHz 以上压
		amb_eq.set_band_gain_db(5, -12.0)  # 8kHz 大幅压
		AudioServer.add_bus_effect(amb_idx, amb_eq, 0)

static func _make_bus(bus_name: StringName, send: StringName) -> int:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		idx = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, send)
	return idx

# 切换空间：一次调用改变整关的听感。
# 只改参数不重建效果器——重建会瞬间吞掉正在播放的声音（展台上听得到"咔"一下）。
static func apply_space(space_id: StringName) -> void:
	build()
	if space_id == _current:
		return
	_current = space_id
	var p := AudioSpace.profile(space_id)
	var verb_idx := AudioServer.get_bus_index(BUS_VERB)
	if verb_idx < 0:
		return

	if _reverb != null:
		_reverb.room_size = float(p["room_size"])
		_reverb.damping = float(p["damping"])
		_reverb.wet = float(p["wet"])
		_reverb.predelay_msec = float(p["predelay"])
	if _tone != null:
		_tone.cutoff_hz = float(p["tone_hz"])
	# 开放空间要整体暗一点：声音跑掉了，先没的是高频。
	if _reverb != null:
		AudioServer.set_bus_volume_db(verb_idx, float(p.get("air_db", 0.0)))

# 给外部（设置菜单）用的主音量。用 linear 0..1。
static func set_master_volume(linear: float) -> void:
	var idx := AudioServer.get_bus_index(&"Master")
	if idx < 0:
		return
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))
	AudioServer.set_bus_mute(idx, linear <= 0.001)

static func current_space() -> StringName:
	return _current
