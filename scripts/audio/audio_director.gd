extends Node
class_name AudioDirector

# 音频调度：把声呐系统已经在算的东西"变成能听见的"。
#
# ── v2 的三个改动 ───────────────────────────────────────────
# 1) 走总线。所有声音不再直连 Master，而是经 SFX / World / Ambience 三条总线
#    送进 Reverb 总线——这样"在楼道里敲"和"在街上敲"才是两件事。
# 2) 音效改离线烘焙。合成器在 tools/bake_audio.gd 里跑一次，运行时只 load。
#    原来运行时合成要 4 秒，玩家会先看到主菜单卡死。
# 3) 补齐身体的声音。撞墙、绊倒、摸读、心跳、呼吸、门锁——这些之前全都没有。
#    在一个靠耳朵理解世界的游戏里，"撞墙没声音"是致命的破绽。
#
# 三条声源，仍然只有三条主结构：
#   1) 敲击音（2D，不定位）—— 这是你自己手里的杆子，永远在你耳边
#   2) 导声抵达（3D，定位）—— 这是墙后传过来的应答，唯一有方向的声源
#   3) 底噪（2D，循环）—— 填掉绝对静音
#
# 刻意不做"每个显影目标响一声"：1-1 一次重敲能扫到十几个目标，
# 那样只会变成一串噪音，玩家反而听不出重点。信息用眼睛（波纹）看，
# 声音只负责三件事——材质身份、"有东西在别处响了"、和"你自己在动"。

const AUDIO_DIR: String = "res://assets/audio/"
const LoopPlayback := preload("res://scripts/audio/loop_playback.gd")
const POOL_SIZE: int = 6
const AMBIENT_DB: float = -26.0
const CHIME_DB: float = 0.5

# 材质 → 脚步音色档。真实世界里鞋底踩在水泥、地毯、积水上完全是三个声音，
# 之前整局只有一种"噗噗"，那是游戏里最明显的假。
const STEP_KIND: Dictionary = {
	&"metal": &"hard",
	&"concrete": &"hard",
	&"plastic": &"hard",
	&"glass": &"hard",
	&"wood": &"soft",
	&"carpet": &"soft",
	&"foam": &"soft",
	&"water": &"water",
}

var _strike: Dictionary = {}       # "metal:0" -> Array[AudioStreamWAV]（变体表）
var _one: Dictionary = {}          # "chime" -> AudioStreamWAV
var _step: Dictionary = {}         # "hard" / "soft" / "water" -> Array（左右脚各一变体）
var _pool: Array[AudioStreamPlayer] = []
var _pool_index: int = 0
var _step_player: AudioStreamPlayer
var _ambient: AudioStreamPlayer
var _ambient_offset := 0.0
var condition: LifeCondition
var _ambient_tween: Tween
var _heart_player: AudioStreamPlayer
var _breath_player: AudioStreamPlayer
var _hear_player: AudioStreamPlayer
var _hearing: float = 1.0
var _step_side: bool = false
var _last_impact_msec: int = 0
var _last_heart_msec: int = 0
var _last_breath_msec: int = 0
var _heart_interval: float = 0.0
var _loaded: bool = false

func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	AudioBus.build()
	_load_streams()

	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.name = "SfxVoice%d" % i
		p.bus = AudioBus.BUS_SFX
		add_child(p)
		_pool.append(p)

	# 脚步声单独一路，不和敲击抢 voice：跑起来时两者会同时响。
	_step_player = AudioStreamPlayer.new()
	_step_player.name = "FootstepVoice"
	_step_player.bus = AudioBus.BUS_SFX
	_step_player.volume_db = -10.0
	add_child(_step_player)

	# 生理音（心跳 / 呼吸 / 耳鸣）走 SFX，因为它们都发生在"你身体里"，
	# 不该有空间反射。音量极低，只在受伤时才会被玩家意识到。
	_heart_player = AudioStreamPlayer.new()
	_heart_player.name = "HeartVoice"
	_heart_player.bus = AudioBus.BUS_SFX
	_heart_player.volume_db = -60.0
	add_child(_heart_player)

	_breath_player = AudioStreamPlayer.new()
	_breath_player.name = "BreathVoice"
	_breath_player.bus = AudioBus.BUS_SFX
	_breath_player.volume_db = -60.0
	add_child(_breath_player)

	_hear_player = AudioStreamPlayer.new()
	_hear_player.name = "HearVoice"
	_hear_player.bus = AudioBus.BUS_SFX
	_hear_player.volume_db = -60.0
	_hear_player.stream = _one.get("tinnitus", null)
	add_child(_hear_player)

	_ambient = AudioStreamPlayer.new()
	_ambient.name = "AmbientBed"
	_ambient.bus = AudioBus.BUS_AMB
	_ambient.stream = _one.get("ambience", null)
	_ambient.volume_db = -60.0
	add_child(_ambient)
	# 底噪延迟 0.3s 淡入，而不是瞬间出现：
	# 一是开场那一秒应该只有玩家自己的呼吸和杆子，二是避免在循环流播放中被强制退出
	# 导致引擎在关闭阶段报 ObjectDB 泄漏（自动化验证要零 WARNING）。
	var start := Timer.new()
	start.name = "AmbientFadeIn"
	start.wait_time = 0.3
	start.one_shot = true
	start.timeout.connect(_start_ambient)
	add_child(start)
	start.start()

	TlaEvents.strike_hit.connect(_on_strike_hit)
	TlaEvents.conduction_finished.connect(_on_conduction_finished)
	TlaEvents.footstep.connect(_on_footstep)
	TlaEvents.impact_hit.connect(_on_impact)
	TlaEvents.market_contact.connect(_on_market_contact)
	TlaEvents.touch_read_started.connect(_on_touch_read)
	TlaEvents.latch_operated.connect(_on_latch)
	TlaEvents.glass_knocked.connect(_on_glass_knocked)
	TlaEvents.lock_step.connect(_on_lock_step)
	TlaEvents.lock_failed.connect(_on_lock_failed)
	TlaEvents.player_died.connect(_on_player_died)
	TlaEvents.level_completed.connect(_on_level_completed)
	TlaInjury.states_changed.connect(_apply_hearing)
	print("[AUDIO] %d strike sets + %d one-shots loaded in %d ms" % [
		_strike.size(), _one.size(), Time.get_ticks_msec() - t0])

# ── 资源加载 ───────────────────────────────────────────────
# 优先 load 烘焙好的 wav；找不到就运行时合成兜底（慢，但不会崩）。
# 兜底路径只在"改了 RECIPES 但忘了重跑 bake"时才会走到，
# 那时候开发者在看控制台，慢几秒无所谓。
func _load_streams() -> void:
	var mats: Array[StringName] = [&"metal", &"wood", &"carpet", &"water", &"foam",
		&"glass", &"plastic", &"concrete"]
	for m in mats:
		for heavy in [false, true]:
			var arr: Array = []
			for v in range(TapSynth.VARIANTS):
				var path := "%sstrike_%s_%s_%d.wav" % [AUDIO_DIR, m,
					"heavy" if heavy else "light", v]
				var s: AudioStreamWAV = _try_load(path)
				if s == null:
					s = TapSynth.build(m, heavy, v)
					push_warning("[AUDIO] 缺烘焙文件，运行时合成：%s" % path)
				arr.append(s)
			_strike["%s:%d" % [m, 1 if heavy else 0]] = arr

	_one["ambience"] = LoopPlayback.load_wave(AUDIO_DIR + "ambience.wav")
	var shots: Array[String] = ["chime", "tinnitus", "impact_light", "impact_heavy",
		"trip", "touch_read", "heartbeat", "breath_in", "breath_out", "latch", "arrival",
		"lock_tone", "deny",
		"death_vehicle", "death_open_manhole", "death_live_wire", "death_falling_sign", "death_fall"]
	for k in shots:
		var s: AudioStreamWAV = _try_load("%s%s.wav" % [AUDIO_DIR, k])
		if s != null:
			_one[k] = s

	# 脚步：硬地 / 软地 / 积水，各两档（脚跟 / 脚尖）。
	for kind in ["hard", "soft", "water"]:
		var arr: Array = []
		for hard in [true, false]:
			var path := "%sfootstep_%s_%s.wav" % [AUDIO_DIR, kind, "hard" if hard else "soft"]
			var s: AudioStreamWAV = _try_load(path)
			if s == null:
				# 兜底：用旧的通用脚步，靠 pitch 拉开差异
				s = TapSynth.build_footstep(hard)
			arr.append(s)
		_step[kind] = arr
	_loaded = true

func _try_load(path: String) -> AudioStreamWAV:
	if not ResourceLoader.exists(path):
		return null
	var res := load(path)
	return res as AudioStreamWAV

# ── 空间 ──────────────────────────────────────────────────
# 由 main.gd 在进关时调用一次。整关的听感（混响长短、明暗）都从这里改。
func apply_space(space_id: StringName) -> void:
	AudioBus.apply_space(space_id)

func _start_ambient() -> void:
	if _ambient.stream == null:
		return
	# headless（自动化验证）下不播底噪。
	# Dummy 音频驱动不推进 playback，循环流会一直挂在 AudioServer 上，
	# 退出时报 "ObjectDB instances leaked / AudioStreamPlaybackWAV"。
	# 这不是运行时问题，但验证脚本要求零 WARNING，所以在这里挡住。
	if DisplayServer.get_name() == "headless":
		return
	_ambient.play()
	if _ambient_tween != null and _ambient_tween.is_valid():
		_ambient_tween.kill()
	_ambient_tween = create_tween()
	_ambient_tween.tween_property(_ambient, "volume_db", AMBIENT_DB + _ambient_offset, 0.9)

func set_ambient_offset(offset_db: float) -> void:
	_ambient_offset = offset_db
	if _ambient != null and _ambient.playing and (_ambient_tween == null or not _ambient_tween.is_running()):
		_ambient.volume_db = AMBIENT_DB + _ambient_offset + linear_to_db(maxf(_hearing, 0.05))

# ── 敲击 ──────────────────────────────────────────────────
func _on_strike_hit(_point: Vector3, _normal: Vector3, collider: Object, is_heavy: bool) -> void:
	var mat_id: StringName = &"wood"
	if collider != null and collider.has_meta("material_id"):
		mat_id = StringName(collider.get_meta("material_id"))
	var set: Array = _strike.get("%s:%d" % [mat_id, 1 if is_heavy else 0], [])
	if set.is_empty():
		return
	var stream: AudioStreamWAV = set[randi() % set.size()]
	var p := _next_voice()
	p.stream = stream
	p.volume_db = linear_to_db(maxf(_hearing, 0.05))
	# 每次再叠一层极小的音高扰动。变体本身已经不同了，但耳朵对
	# "同一个采样重复"极其敏感（机关枪效应），多加一层保险。
	p.pitch_scale = randf_range(0.985, 1.015)
	p.play()

# 头部受伤后的听力衰减：所有敲击音和底噪一起压低。
# 只压音量、不改音色——"声音变闷"是耳机坏了，"声音变远"才是耳朵受伤。
func _apply_hearing() -> void:
	_hearing = TlaInjury.hearing_scale()
	var db := linear_to_db(maxf(_hearing, 0.05))
	if _ambient != null:
		_ambient.volume_db = AMBIENT_DB + _ambient_offset + db
	if _step_player != null:
		_step_player.volume_db = -10.0 + db
	# 重伤时耳鸣：一条持续的高频细线。这是"听力正在坏掉"最直接的听觉证据，
	# 比把音量调小有效得多——调小只是像关小了旋钮，耳鸣是身体在响。
	if _hear_player != null:
		if _hearing < 0.92 and _hear_player.stream != null:
			if not _hear_player.playing:
				_hear_player.play()
			var amt: float = clampf((1.0 - _hearing) / 0.45, 0.0, 1.0)
			_hear_player.volume_db = lerpf(-46.0, -20.0, amt)
		elif _hear_player.playing:
			_hear_player.stop()

# ── 脚步 ──────────────────────────────────────────────────
func _on_footstep(intensity: float, material_id: StringName = &"concrete") -> void:
	if _step_player == null:
		return
	var kind: StringName = STEP_KIND.get(material_id, &"hard")
	var arr: Array = _step.get(kind, [])
	if arr.is_empty():
		return
	# 左右脚交替：同一段音频连播两次听起来像机械，
	# 换音色 + 微调音高就能骗过耳朵。
	_step_side = not _step_side
	_step_player.stream = arr[0 if _step_side else 1]
	# 材质决定音高：地毯闷、水泥脆。同一个采样靠 pitch 拉不开这么多，
	# 但配合下面按材质的音量差，够用了。
	var pitch := randf_range(0.95, 1.05)
	match kind:
		&"soft":
			pitch *= 0.90
		&"water":
			pitch *= 1.12
	_step_player.pitch_scale = pitch
	var mat_db: float = -2.5 if kind == &"hard" else -5.5
	_step_player.volume_db = -10.0 + mat_db + linear_to_db(maxf(_hearing, 0.2)) \
		+ lerpf(-3.0, 3.0, clampf(intensity, 0.0, 1.0))
	_step_player.play()

# ── 身体反馈 ──────────────────────────────────────────────
# 撞墙 / 绊倒。severity 决定用轻档还是重档。
func _on_impact(kind: String, severity: float) -> void:
	var now := Time.get_ticks_msec()
	# 防抖：move_and_slide 一帧能报好几次碰撞，不拦会变成一串爆豆。
	if now - _last_impact_msec < 240:
		return
	_last_impact_msec = now
	var key := "trip" if kind == "trip" else ("impact_heavy" if kind == "market_head" or severity > 0.6 else "impact_light")
	_play_contact(key, -1.0)

func _on_market_contact(zone: StringName) -> void:
	# 轻触与跑撞使用相同的部位音色，但不占用冲撞的冷却时间。
	var key := "trip" if zone == &"trip" else ("impact_heavy" if zone == &"head" else "impact_light")
	_play_contact(key, -12.0)

func _play_contact(key: String, gain_db: float) -> void:
	var s: AudioStreamWAV = _one.get(key, null)
	if s == null:
		return
	var p := _next_voice()
	p.stream = s
	p.volume_db = linear_to_db(maxf(_hearing, 0.1)) + gain_db
	p.pitch_scale = randf_range(0.94, 1.06)
	p.play()

func _on_touch_read() -> void:
	var s: AudioStreamWAV = _one.get("touch_read", null)
	if s == null:
		return
	var p := _next_voice()
	p.stream = s
	p.volume_db = -4.0
	p.pitch_scale = randf_range(0.92, 1.08)
	p.play()

func _on_latch() -> void:
	var s: AudioStreamWAV = _one.get("latch", null)
	if s == null:
		return
	var p := _next_voice()
	p.stream = s
	p.volume_db = -3.0
	p.pitch_scale = randf_range(0.97, 1.03)
	p.play()

# 玻璃：3D 定位在敲击点。玻璃的高频尾巴会被墙面反射，
# 所以它走 World 总线（有混响），而不是和手里的盲杖一起走 SFX。
func _on_glass_knocked(point: Vector3, is_heavy: bool) -> void:
	var set: Array = _strike.get("glass:%d" % (1 if is_heavy else 0), [])
	if set.is_empty():
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = set[randi() % set.size()]
	p.bus = AudioBus.BUS_WORLD
	p.unit_size = 4.5
	p.max_distance = 45.0
	p.volume_db = -4.0 + linear_to_db(maxf(_hearing, 0.1))
	p.pitch_scale = randf_range(0.985, 1.015)
	add_child(p)
	p.global_position = point
	p.play()
	p.finished.connect(p.queue_free)

# ── 死亡 ──────────────────────────────────────────────────
# 死亡音效盖过一切。环境底噪和心跳立刻**停掉**，不是渐弱——
# 死亡的那一刻，世界的声音应该消失，而不是"变小"。
# 这是整个游戏里唯一一次允许粗暴地掐断声音的地方。
func _on_player_died(_reason: String, kind: String) -> void:
	if _ambient_tween != null and _ambient_tween.is_valid():
		_ambient_tween.kill()
		_ambient_tween = null
	for p in [_ambient, _heart_player, _breath_player, _hear_player]:
		if p != null and p.playing:
			p.stop()
	# 手里的杆子也不响了：死亡不是"再敲一下"能解决的。
	for p in _pool:
		if p.playing:
			p.stop()

	var s: AudioStreamWAV = _one.get("death_" + kind, null)
	if s == null:
		s = _one.get("death_fall", null)
	if s == null:
		return
	# 独立播放器：不占 voice 池，也不被上面的 stop 波及
	var voice := AudioStreamPlayer.new()
	voice.name = "DeathVoice"
	voice.stream = s
	voice.bus = AudioBus.BUS_SFX
	voice.volume_db = 0.0
	add_child(voice)
	voice.play()

# ── 到达 ──────────────────────────────────────────────────
# 通关不是"胜利"，是"到了"。所以不做号角、不做和弦，
# 只有一声手掌拍在栏杆上的实响——然后环境音慢慢退下去，
# 因为这段路结束了。
func _on_level_completed(_level_id: int, _style: StringName) -> void:
	var s: AudioStreamWAV = _one.get("arrival", null)
	# 无窗口测试不会推进虚拟音频的播放指针，快速连换场景时会滞留上一段的声音。
	if s != null and DisplayServer.get_name() != "headless":
		var p := _next_voice()
		p.stream = s
		p.volume_db = -4.0
		p.pitch_scale = randf_range(0.98, 1.02)
		p.play()
	# 3.2 秒后 main.gd 会重载场景。底噪在这之前先淡掉，
	# 否则切场景时会"咔"一声截断——那是整个流程里最刺耳的一下。
	if _ambient_tween != null and _ambient_tween.is_valid():
		_ambient_tween.kill()
	if _ambient != null:
		_ambient_tween = create_tween()
		_ambient_tween.tween_property(_ambient, "volume_db", -60.0, 2.4)
		_ambient_tween.tween_callback(_ambient.stop)

# ── 序列锁 ────────────────────────────────────────────────
# 进度编码成音高。这是整个游戏里最重要的一条无障碍设计：
# 序列锁要求按顺序敲，如果进度只在屏幕上，看不见的玩家就永远解不开。
# 现在他不需要看——第一步是 660Hz，第二步 ×1.25，第三步 ×1.5，
# 音高越高离开门越近。这是可以"数"出来的。
func _on_lock_step(step: int, total: int) -> void:
	var s: AudioStreamWAV = _one.get("lock_tone", null)
	if s == null:
		return
	var p := _next_voice()
	p.stream = s
	# 五声音阶上行：1.00 / 1.25 / 1.50 / 1.87 / 2.00
	# 用纯五度而不是等距半音，因为五度听起来是"同一件事在往上走"，
	# 半音听起来像"换了一件事"。
	var ladder: Array[float] = [1.0, 1.25, 1.50, 1.87, 2.0]
	var idx: int = clampi(step - 1, 0, ladder.size() - 1)
	if total > ladder.size():
		# 超过五步的锁：在五度阶梯上继续往上，每圈翻一倍
		var over: int = (step - 1) / ladder.size()
		idx = (step - 1) % ladder.size()
		p.pitch_scale = ladder[idx] * pow(2.0, float(over))
	else:
		p.pitch_scale = ladder[idx]
	p.volume_db = -5.0
	p.play()

func _on_lock_failed() -> void:
	var s: AudioStreamWAV = _one.get("deny", null)
	if s == null:
		return
	var p := _next_voice()
	p.stream = s
	p.volume_db = -8.0
	p.pitch_scale = randf_range(0.97, 1.03)
	p.play()

# ── 生理循环 ──────────────────────────────────────────────
# 心跳和呼吸不挂在事件上，是持续状态：伤越重跳得越快越响。
# 这两条只在真实模式下出现，且始终压在很低的电平——它们不该抢注意力，
# 只该在玩家停下来喘气的时候，突然意识到"我在害怕"。
func _process(delta: float) -> void:
	if (not TlaInjury.realism and condition == null) or DisplayServer.get_name() == "headless":
		return
	var now := Time.get_ticks_msec()
	var dmg: float = clampf(1.0 - TlaInjury.head / 100.0, 0.0, 1.0)
	var leg_dmg: float = clampf(1.0 - TlaInjury.leg / 100.0, 0.0, 1.0)
	var stress: float = maxf(dmg, leg_dmg * 0.7)
	if condition != null:
		stress = maxf(stress, condition.tension * 0.76 + condition.fatigue * 0.38)
		stress = minf(stress, 1.0)

	if stress > 0.12:
		var interval: float = lerpf(1.15, 0.42, stress)
		if now - _last_heart_msec > int(interval * 1000.0):
			_last_heart_msec = now
			var s: AudioStreamWAV = _one.get("heartbeat", null)
			if s != null:
				_heart_player.stream = s
				_heart_player.volume_db = lerpf(-34.0, -14.0, stress)
				_heart_player.pitch_scale = lerpf(0.92, 1.10, stress)
				_heart_player.play()

	if stress > 0.28:
		var bint: float = lerpf(3.6, 2.1, stress)
		if now - _last_breath_msec > int(bint * 1000.0):
			_last_breath_msec = now
			var inhale: bool = randf() < 0.5
			var s: AudioStreamWAV = _one.get("breath_in" if inhale else "breath_out", null)
			if s != null:
				_breath_player.stream = s
				_breath_player.volume_db = lerpf(-30.0, -18.0, stress)
				_breath_player.pitch_scale = randf_range(0.95, 1.05)
				_breath_player.play()

# ── 导声抵达 ──────────────────────────────────────────────
# 3D 播放，位置在远端。玩家听到"墙后有人应了一声"。
func _on_conduction_finished(far_point: Vector3) -> void:
	var s: AudioStreamWAV = _one.get("chime", null)
	if s == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.bus = AudioBus.BUS_WORLD
	p.unit_size = 5.0
	p.max_distance = 60.0
	p.volume_db = CHIME_DB
	add_child(p)
	p.global_position = far_point
	p.play()
	p.finished.connect(p.queue_free)

func _next_voice() -> AudioStreamPlayer:
	for p in _pool:
		if not p.playing:
			return p
	var p := _pool[_pool_index]
	_pool_index = (_pool_index + 1) % _pool.size()
	return p

# 退出时先停播再释放：AudioServer 在仍有 playback 的情况下清理，
# 会在退出阶段报 "ObjectDB instances leaked"。停播后引用正常归还。
func _exit_tree() -> void:
	if _ambient_tween != null:
		_ambient_tween.kill()
		_ambient_tween = null
	for p in _pool:
		if p.playing:
			p.stop()
		p.stream = null
	for p in [_ambient, _step_player, _heart_player, _breath_player, _hear_player]:
		if p != null:
			if p.playing:
				p.stop()
			p.stream = null
	_strike.clear()
	_one.clear()
	_step.clear()
