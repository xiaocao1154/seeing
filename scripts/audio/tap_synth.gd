extends RefCounted
class_name TapSynth

# 程序化音效合成 v2 —— 从"加法正弦"升级到"物理模态合成"。
#
# 为什么不用采样：这个游戏的音色不是拿来"好听"的，是拿来**编码信息**的。
# 金属 / 木 / 地毯 / 水 / 棉 / 玻璃 必须能在 0.2 秒内被耳朵分辨，轻重两档还要
# 明显拉开。合成能精确控制衰减曲线与泛音比，采样反而要反复试听挑素材。
# 附带好处：零授权风险、零文件体积、改一个数字就换音色。
#
# ── v1 为什么不真实 ──────────────────────────────────────────
# v1 是 3 个正弦 × 同一个 exp(-t/decay)。真实物体不是这样：
#   1) 每个模态有自己的阻尼，**频率越高衰减越快**（金属慢、木头快、地毯极快）。
#      共用 decay 会让高频和低频一起消失，听起来像合成器而不是实体。
#   2) 激励的频谱有上限。接触时间越长，高频模态越激不起来——这就是"软"的物理来源。
#      v1 完全没有这一层，所以所有材质都"亮"，只是音量不同。
#   3) 真实物体的模态**不是整数倍谐波**。整数比听起来像管风琴。
#   4) 每次敲击的击点、力度、角度都不同，模态增益会有微差。固定波形连敲就是机关枪。
#
# ── v2 的模型 ────────────────────────────────────────────────
#   f_n   = f0 · (n+1)^spread · (1 ± inharmonic)      模态频率（非谐波）
#   τ_n   = τ0 · (n+1)^(-damping_exp)                  模态阻尼（高频更快）
#   a_n   = (n+1)^(-gain_exp) / (1 + (f_n/f_bright)^1.5)  模态增益（含激励低通）
#   y(t)  = Σ a_n · (1 - e^(-t/attack)) · e^(-t/τ_n) · sin(2π f_n t)
#
# 四个参数（spread / damping_exp / gain_exp / f_bright）就定义了一个材质的"性格"：
#   damping_exp 小 → 高频能撑住 → 亮而长（金属、玻璃）
#   damping_exp 大 → 高频立刻死 → 闷（木、地毯）
#   f_bright 低   → 高频根本激不起来 → 软（地毯、棉）
# 这三个数字一改，音色就从"钢管"变成"地毯"，不需要重新采样。

# 44.1kHz：敲击音的频谱重心在 6kHz 以下，但"硬"和"空气感"来自 8–16kHz 那一段。
# 22050 会把 11kHz 以上直接切掉，金属和玻璃听起来就永远差一口气。
#
# 代价是合成耗时翻倍（44100 × 12 模态 × 1.8s ≈ 1 秒/流）。所以合成不在运行时做——
# 由 tools/bake_audio.gd 离线烘成 .wav，运行时直接 load。改音色 = 重跑一次烘焙。
const SAMPLE_RATE: int = 44100
const MAX_SECONDS: float = 2.6

# 正弦查表：GDScript 里 sin() 是最大的性能瓶颈。
# 2048 点 + 线性插值，误差 < 1e-5，比直接调 sin() 快 4 倍以上。
const TABLE_BITS: int = 11
const TABLE_SIZE: int = 1 << TABLE_BITS
const TABLE_MASK: int = TABLE_SIZE - 1
static var _sin_table: PackedFloat32Array = PackedFloat32Array()

static func _ensure_table() -> void:
	if _sin_table.size() == TABLE_SIZE + 1:
		return
	_sin_table.resize(TABLE_SIZE + 1)
	for i in range(TABLE_SIZE + 1):
		_sin_table[i] = sin(TAU * float(i) / float(TABLE_SIZE))

# 材质配方。
#   f0        基础模态频率（重敲会整体降调，模拟更大的接触面积）
#   modes     离散模态数量。这些负责"音高感"，覆盖 f0 到约 4×f0
#   spread    频率分布指数。1.0 = 谐波（弦）；<1 高频更密（板/壳）；>1 高频更疏
#   decay0    最低模态的衰减时间常数（秒）
#   damp_exp  阻尼随频率的指数。0.4 = 金属长鸣，2.2 = 地毯瞬灭
#   gain_exp  增益随频率的指数
#   inharm    非谐波抖动幅度。0.05 起才有"实体感"，超过 0.12 会跑调
#   bright    激励低通截止（Hz）。软材料这个值很低，高频模态根本激不起来
#   click     接触瞬态强度
#   click_ms  瞬态宽度（毫秒）。越短越"硬"
#   noise     材质本底噪声（粗糙表面的沙沙）
#   peak      归一化峰值
#   glide     起音后音高下滑比例（水的涟漪）
#   tremolo   振幅颤动深度（水的波光）
#
#   body      噪声共振峰群 [[中心频率, Q, 增益], ...] —— 材质身份的真正来源
#   body_decay 共振群衰减时间常数（秒）
#   body_env_ms 共振群起振时间（毫秒）。越短越"脆"
#
# 为什么必须有 body：只用离散模态时，金属的最高模态只到 2.3kHz，
# 频谱上半部分完全空白——听起来像闷鼓而不是钢管。真实的金属敲击里，
# 高频是一整片**密集到耳朵分不开的共振群**，它们不构成音高，但构成"金属味"。
# 木头是同样的道理：你听不出木头的模态频率，但你能一耳朵分出木头和塑料，
# 靠的就是这层噪声共振的频谱包络。
const RECIPES: Dictionary = {
	# 金属：钢管、护栏、电梯门。非谐波密集，高频能撑住，所以"叮——"拖得长。
	&"metal": {
		"f0": 268.0, "modes": 11, "spread": 0.92, "decay0": 0.52,
		"damp_exp": 0.40, "gain_exp": 0.90, "inharm": 0.058,
		"bright": 12000.0, "click": 0.40, "click_ms": 0.50,
		"noise": 0.09, "peak": 0.84, "glide": 0.0, "tremolo": 0.0,
		"body": [[2380.0, 15.0, 0.30], [3960.0, 19.0, 0.23], [6180.0, 24.0, 0.14]],
		"body_decay": 0.40, "body_env_ms": 1.1,
	},
	# 木：门板、木箱、旧地板。近谐波，高频死得快，所以是"咚"不是"叮"。
	&"wood": {
		"f0": 156.0, "modes": 9, "spread": 1.02, "decay0": 0.24,
		"damp_exp": 1.18, "gain_exp": 1.30, "inharm": 0.038,
		"bright": 3800.0, "click": 0.26, "click_ms": 1.30,
		"noise": 0.09, "peak": 0.64, "glide": 0.0, "tremolo": 0.0,
		"body": [[860.0, 5.5, 0.26], [1580.0, 7.0, 0.15]],
		"body_decay": 0.080, "body_env_ms": 1.8,
	},
	# 地毯：模态极少、极低、极短。几乎没有音高，只有一团"噗"。
	&"carpet": {
		"f0": 78.0, "modes": 5, "spread": 1.15, "decay0": 0.075,
		"damp_exp": 2.10, "gain_exp": 1.85, "inharm": 0.030,
		"bright": 850.0, "click": 0.08, "click_ms": 3.20,
		"noise": 0.055, "peak": 0.30, "glide": 0.0, "tremolo": 0.0,
		"body": [[310.0, 2.6, 0.18]],
		"body_decay": 0.028, "body_env_ms": 3.5,
	},
	# 水：浅积水。模态不规律 + 音高下滑 + 振幅颤动 = 涟漪。
	&"water": {
		"f0": 372.0, "modes": 8, "spread": 0.94, "decay0": 0.30,
		"damp_exp": 0.88, "gain_exp": 1.10, "inharm": 0.075,
		"bright": 4200.0, "click": 0.20, "click_ms": 1.80,
		"noise": 0.15, "peak": 0.56, "glide": 0.17, "tremolo": 0.28,
		"body": [[1080.0, 6.5, 0.17], [2150.0, 8.5, 0.10]],
		"body_decay": 0.160, "body_env_ms": 2.2,
	},
	# 吸音棉：物理上就是把声能变成热。几乎没有共振，只剩接触本身。
	&"foam": {
		"f0": 58.0, "modes": 3, "spread": 1.30, "decay0": 0.032,
		"damp_exp": 2.60, "gain_exp": 2.10, "inharm": 0.020,
		"bright": 420.0, "click": 0.035, "click_ms": 5.50,
		"noise": 0.018, "peak": 0.085, "glide": 0.0, "tremolo": 0.0,
		"body": [[250.0, 2.0, 0.05]],
		"body_decay": 0.018, "body_env_ms": 5.0,
	},
	# 玻璃：模态极密、极亮、衰减极慢。碰一下会"嗡"很久——这是玻璃门谜题的听觉签名。
	&"glass": {
		"f0": 512.0, "modes": 12, "spread": 0.80, "decay0": 0.68,
		"damp_exp": 0.28, "gain_exp": 0.80, "inharm": 0.044,
		"bright": 16000.0, "click": 0.30, "click_ms": 0.38,
		"noise": 0.07, "peak": 0.72, "glide": 0.0, "tremolo": 0.0,
		"body": [[3180.0, 20.0, 0.26], [5340.0, 26.0, 0.20], [8420.0, 32.0, 0.12]],
		"body_decay": 0.52, "body_env_ms": 0.8,
	},
	# 塑料 / 亚克力：门牌、按钮、扶手带。中频，短促，有点"啪"。
	&"plastic": {
		"f0": 412.0, "modes": 7, "spread": 0.98, "decay0": 0.115,
		"damp_exp": 1.42, "gain_exp": 1.20, "inharm": 0.044,
		"bright": 6200.0, "click": 0.30, "click_ms": 0.90,
		"noise": 0.08, "peak": 0.50, "glide": 0.0, "tremolo": 0.0,
		"body": [[1380.0, 9.0, 0.22], [2540.0, 11.0, 0.13]],
		"body_decay": 0.062, "body_env_ms": 1.4,
	},
	# 混凝土 / 砖墙：极低频，极短，几乎没有音高。撞墙和敲墙都用它。
	&"concrete": {
		"f0": 92.0, "modes": 6, "spread": 1.08, "decay0": 0.055,
		"damp_exp": 1.90, "gain_exp": 1.60, "inharm": 0.028,
		"bright": 1400.0, "click": 0.14, "click_ms": 2.40,
		"noise": 0.06, "peak": 0.36, "glide": 0.0, "tremolo": 0.0,
		"body": [[370.0, 3.2, 0.20], [690.0, 4.0, 0.12]],
		"body_decay": 0.042, "body_env_ms": 3.0,
	},
}

# 每次敲击的微变化档位数。
# 固定波形连敲 = 机关枪；三个变体随机轮换，耳朵就听不出重复。
const VARIANTS: int = 3

static func build(material_id: StringName, is_heavy: bool, variant: int = 0) -> AudioStreamWAV:
	_ensure_table()
	var r: Dictionary = RECIPES.get(material_id, RECIPES[&"wood"])
	var heavy := is_heavy

	# 重敲：整体降调 + 衰减拉长 + 亮度略降。
	# 物理上重敲的接触时间更长（形变大），高频反而被吃掉一点——
	# 但主观上要"更响更厚"，所以用低频增益补回来。
	var f0: float = float(r["f0"]) * (0.74 if heavy else 1.0)
	var decay0: float = float(r["decay0"]) * (1.72 if heavy else 1.0)
	var bright: float = float(r["bright"]) * (0.86 if heavy else 1.0)
	var mode_count: int = int(r["modes"])
	var spread: float = float(r["spread"])
	var damp_exp: float = float(r["damp_exp"])
	var gain_exp: float = float(r["gain_exp"])
	var inharm: float = float(r["inharm"])
	var glide: float = float(r["glide"])
	var trem: float = float(r["tremolo"])
	var noise_amt: float = float(r["noise"])
	var click: float = float(r["click"])
	var click_ms: float = float(r["click_ms"]) * (1.25 if heavy else 1.0)
	var peak: float = float(r["peak"]) * (1.10 if heavy else 1.0)

	# 种子固定：同一个 (材质, 力度, 变体) 每次生成完全一样的波形。
	# 用 randf() 无种子会在每次启动时得到不同音色，调平衡就失去参照。
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s|%d|%d" % [material_id, 1 if heavy else 0, variant])

	# ── 预计算模态表 ──
	var n_modes: int = mode_count
	var freqs := PackedFloat32Array(); freqs.resize(n_modes)
	var taus := PackedFloat32Array(); taus.resize(n_modes)
	var amps := PackedFloat32Array(); amps.resize(n_modes)
	var phases := PackedFloat32Array(); phases.resize(n_modes)
	var max_tau: float = 0.001
	for n in range(n_modes):
		var idx := float(n + 1)
		# 非谐波：真实物体的模态比不是整数。抖动 ±inharm，金属最明显。
		var f: float = f0 * pow(idx, spread) * (1.0 + inharm * rng.randf_range(-1.0, 1.0))
		# 变体间再加一层更小的整体偏移，模拟击点不同造成的频率微移
		f *= 1.0 + 0.004 * float(variant)
		var tau: float = decay0 * pow(idx, -damp_exp)
		# 激励低通：f_bright 以上激不起来。这一项就是"软硬"的物理来源。
		var exc: float = 1.0 / (1.0 + pow(f / maxf(bright, 50.0), 1.5))
		var a: float = pow(idx, -gain_exp) * exc
		# 变体间模态增益微差：击点偏一点，某些模态就强一点
		a *= 1.0 + 0.22 * rng.randf_range(-1.0, 1.0)
		freqs[n] = f
		taus[n] = tau
		amps[n] = a
		phases[n] = rng.randf() * TAU
		if tau > max_tau:
			max_tau = tau

	# 时长：最慢模态衰减到 -60dB 大约需要 3.5τ。金属 0.52 → 1.8s。
	var duration: float = minf(max_tau * 3.4 + 0.05, MAX_SECONDS)
	var count: int = int(duration * float(SAMPLE_RATE))

	# 相位增量（查表单位），预计算避免循环内除法
	var incs := PackedFloat32Array(); incs.resize(n_modes)
	for n in range(n_modes):
		incs[n] = freqs[n] * float(TABLE_SIZE) / float(SAMPLE_RATE)

	var samples := PackedFloat32Array(); samples.resize(count)
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)

	# 包络递推系数：env *= decay_mul 每采样一次乘法，替代 exp(-t/τ)。
	# 这是整个合成器最关键的性能优化——exp() 是 GDScript 里最贵的数学函数，
	# 原来 12 模态 × 48000 采样 = 57 万次 exp 调用，全换成乘法后快一个数量级。
	var decay_mul := PackedFloat32Array(); decay_mul.resize(n_modes)
	var env := PackedFloat32Array(); env.resize(n_modes)
	for n in range(n_modes):
		decay_mul[n] = exp(-1.0 / (maxf(taus[n], 0.002) * float(SAMPLE_RATE)))
		env[n] = 1.0

	var click_tau: float = maxf(click_ms * 0.001, 0.0002)
	var inv_click: float = 1.0 / click_tau
	var click_mul: float = exp(-1.0 / (click_tau * float(SAMPLE_RATE)))
	var click_env: float = 1.0

	# ── 噪声共振群 ──
	# 离散模态只给"音高"，共振群给"这是什么做的"。
	# 三个并联的带通 biquad（RBJ cookbook 公式），共用一路白噪声激励。
	# Q 越高越"金属"，Q 低就变成"沙沙"——这就是金属和木头的分界线。
	var body_spec: Array = r.get("body", [])
	var n_body: int = body_spec.size()
	var b_b0 := PackedFloat32Array(); b_b0.resize(n_body)
	var b_b1 := PackedFloat32Array(); b_b1.resize(n_body)
	var b_b2 := PackedFloat32Array(); b_b2.resize(n_body)
	var b_a1 := PackedFloat32Array(); b_a1.resize(n_body)
	var b_a2 := PackedFloat32Array(); b_a2.resize(n_body)
	var b_gain := PackedFloat32Array(); b_gain.resize(n_body)
	var b_s1 := PackedFloat32Array(); b_s1.resize(n_body)
	var b_s2 := PackedFloat32Array(); b_s2.resize(n_body)
	for k in range(n_body):
		var spec: Array = body_spec[k]
		# 重敲时共振峰整体下移：接触面积大，激起的振动模式更低更宽
		var bf: float = float(spec[0]) * (0.88 if heavy else 1.0)
		var bq: float = float(spec[1])
		var bg: float = float(spec[2])
		var w0: float = TAU * bf / float(SAMPLE_RATE)
		var sw: float = sin(w0)
		var cw: float = cos(w0)
		var alpha: float = sw / (2.0 * maxf(bq, 0.5))
		var a0: float = 1.0 + alpha
		b_b0[k] = alpha / a0
		b_b1[k] = 0.0
		b_b2[k] = -alpha / a0
		b_a1[k] = -2.0 * cw / a0
		b_a2[k] = (1.0 - alpha) / a0
		b_gain[k] = bg
		b_s1[k] = 0.0
		b_s2[k] = 0.0

	var body_decay: float = float(r.get("body_decay", 0.1)) * (1.5 if heavy else 1.0)
	var body_mul: float = exp(-1.0 / (maxf(body_decay, 0.004) * float(SAMPLE_RATE)))
	var body_env: float = 1.0
	var prev_white: float = 0.0

	# 起振斜坡 0.8ms：直接 0 起跳会有直流突变，展台音箱会"啪"一声
	var inv_attack: float = 1.0 / (0.0008 * float(SAMPLE_RATE))
	# 本底噪声包络的递推系数（固定 9.0 时间常数）
	var noise_mul: float = exp(-1.0 / (0.1111 * float(SAMPLE_RATE)))
	var noise_env: float = 1.0
	var glide_norm: float = 1.0 / (0.30 * float(SAMPLE_RATE))
	var table := _sin_table
	var table_f: float = float(TABLE_SIZE)
	var max_abs: float = 0.0001

	for i in range(count):
		# 起振斜坡（用计数器代替 t/inv_attack 的除法）
		var attack: float = float(i) * inv_attack
		if attack > 1.0:
			attack = 1.0
		var v: float = 0.0
		# 音高下滑（水）：所有模态一起滑，产生"咕咚"的下坠感
		var bend: float = 1.0
		if glide > 0.0:
			var g: float = float(i) * glide_norm
			if g > 1.0:
				g = 1.0
			bend = 1.0 - glide * g
		var n: int = 0
		while n < n_modes:
			var e: float = env[n] * decay_mul[n]
			env[n] = e
			# 1e-4 以下这个模态已经彻底听不见，跳过查表省算力。
			# 阈值不能太高（1e-3），否则金属的长尾会被硬切，听起来像被掐断。
			if e > 0.0001:
				var ph: float = phases[n] + incs[n] * bend
				# 条件减法代替 fmod：incs 最大 ≈ 992 < 2048，单次减法一定够。
				if ph >= table_f:
					ph -= table_f
				phases[n] = ph
				var pi: int = int(ph)
				# 线性插值查表，误差 < 1e-5，听不出量化
				var s: float = table[pi] + (table[pi + 1] - table[pi]) * (ph - float(pi))
				v += s * amps[n] * e
			n += 1
		v *= attack
		# 噪声共振群：材质身份层。和离散模态并行，但衰减更慢/更快由材质决定。
		if n_body > 0:
			body_env *= body_mul
			if body_env > 0.0006:
				var white: float = rng.randf_range(-1.0, 1.0)
				# 一阶低通：真实接触激励不是全频白噪，表面粗糙度自带高频滚降。
				# 混一半前值 = 截止约 fs/4，便宜且够用。
				var exc_in: float = (white + prev_white) * 0.5
				prev_white = white
				var bsum: float = 0.0
				var k: int = 0
				while k < n_body:
					# Transposed Direct Form II：比 DF1 少一半状态，数值更稳
					var y: float = b_b0[k] * exc_in + b_s1[k]
					b_s1[k] = b_b1[k] * exc_in - b_a1[k] * y + b_s2[k]
					b_s2[k] = b_b2[k] * exc_in - b_a2[k] * y
					bsum += y * b_gain[k]
					k += 1
				v += bsum * body_env
		if heavy:
			# 重敲的体感低频：55Hz，独立包络。
			# 让力度差异不只是"音量变大"，而是胸腔能感觉到的那一下。
			v += sin(TAU * 55.0 * float(i) * inv_sr) * 0.42 * exp(-float(i) * inv_sr * 1.6)
		if trem > 0.0:
			v *= 1.0 - trem * 0.5 * (1.0 + sin(TAU * 13.0 * float(i) * inv_sr))
		# 接触瞬态：极短噪声，决定音头硬度。包络递推，不用 exp。
		click_env *= click_mul
		if click_env > 0.0005:
			v += rng.randf_range(-1.0, 1.0) * click * click_env
		# 材质本底：粗糙表面接触时的沙沙声，随主包络一起消失
		if noise_amt > 0.0:
			noise_env *= noise_mul
			v += rng.randf_range(-1.0, 1.0) * noise_amt * noise_env * 0.5
		samples[i] = v
		var av: float = absf(v)
		if av > max_abs:
			max_abs = av

	# 尾部淡出 20ms：截断在非零值上会产生"咔"的爆音，
	# 尤其是金属这种衰减很慢的材质，2.4s 上限可能正好切在还在响的地方。
	var fade_n: int = min(int(0.02 * float(SAMPLE_RATE)), count)
	for i in range(fade_n):
		var k: float = float(i) / float(fade_n)
		samples[count - fade_n + i] *= k

	return _to_stream(samples, peak / max_abs)

# 导声抵达远端的"应答"：两音上行。
# 这是整个游戏唯一一个 3D 定位音——唯一一个"从别的地方传过来"的声音。
static func build_chime() -> AudioStreamWAV:
	_ensure_table()
	var duration := 1.1
	var count := int(duration * float(SAMPLE_RATE))
	var samples := PackedFloat32Array(); samples.resize(count)
	# 784 = G5，1174.7 = D6。纯五度，不协和也不甜，就是"有人应了一声"。
	var notes: Array = [[784.0, 0.0, 0.42], [1174.7, 0.13, 0.36]]
	var max_abs: float = 0.0001
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var v: float = 0.0
		for note in notes:
			var f: float = float(note[0])
			var start: float = float(note[1])
			var tau: float = float(note[2])
			if t < start:
				continue
			var lt: float = t - start
			# 每个音两个模态（基频 + 八度），八度衰减更快——和真实钟体一致
			var e1: float = exp(-lt / tau) * minf(lt / 0.004, 1.0)
			var e2: float = exp(-lt / (tau * 0.55)) * minf(lt / 0.004, 1.0)
			v += sin(TAU * f * lt) * e1 + 0.30 * sin(TAU * f * 2.0 * lt) * e2
		samples[i] = v
		max_abs = maxf(max_abs, absf(v))
	return _to_stream(samples, 0.55 / max_abs)

# 环境底噪 v2：粉红噪声 + 极低频建筑嗡鸣。
#
# v1 是 55/82.5/110 Hz 三个正弦叠加，听起来像变压器——那是"故障设备"的声音，
# 不是"空间"的声音。真实的室内底噪是宽带的、无调性的：空调、远处车流、
# 楼体传导的低频振动，混在一起是一层听不出音高的"沙"。
#
# 粉红噪声（1/f 频谱）比白噪声更接近真实环境：白噪声听起来像电视雪花，
# 粉红噪声听起来像"空气"。
static func build_ambience(seconds: float = 6.0) -> AudioStreamWAV:
	_ensure_table()
	# 多生成 25% 用于首尾交叉淡化：粉红噪声不是周期信号，
	# 直接 loop 会在接缝处"啪"一下。
	var fade_sec: float = seconds * 0.25
	var total_sec: float = seconds + fade_sec
	var count: int = int(total_sec * float(SAMPLE_RATE))
	var raw := PackedFloat32Array(); raw.resize(count)

	# Paul Kellet 粉红噪声滤波器：6 个一阶极点逼近 -3dB/oct。
	# 这是音频界的标准做法，误差在 0.05dB 以内。
	var b0 := 0.0
	var b1 := 0.0
	var b2 := 0.0
	var b3 := 0.0
	var b4 := 0.0
	var b5 := 0.0
	var b6 := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x7A11
	var max_abs: float = 0.0001
	for i in range(count):
		var white: float = rng.randf_range(-1.0, 1.0)
		b0 = 0.99886 * b0 + white * 0.0555179
		b1 = 0.99332 * b1 + white * 0.0750759
		b2 = 0.96900 * b2 + white * 0.1538520
		b3 = 0.86650 * b3 + white * 0.3104856
		b4 = 0.55000 * b4 + white * 0.5329522
		b5 = -0.7616 * b5 - white * 0.0168980
		var pink: float = b0 + b1 + b2 + b3 + b4 + b5 + b6 + white * 0.5362
		b6 = white * 0.115926
		raw[i] = pink
		var av: float = absf(pink)
		if av > max_abs:
			max_abs = av

	# 极低频建筑嗡鸣：38Hz（楼体）+ 57Hz（远处交通的次谐波）。
	# 电平很低，不参与"听得清"，只参与"这个地方是活的"。
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		raw[i] = raw[i] / max_abs * 0.72 \
			+ sin(TAU * 38.0 * t) * 0.16 \
			+ sin(TAU * 57.0 * t) * 0.09

	# 首尾交叉淡化：取 [0, seconds) 作为循环体，
	# 把后面的 fade_sec 段按权重混进开头，接缝处一阶连续。
	var body: int = int(seconds * float(SAMPLE_RATE))
	var fade_n: int = count - body
	var out := PackedFloat32Array(); out.resize(body)
	for i in range(body):
		out[i] = raw[i]
	for i in range(fade_n):
		if i >= body:
			break
		var w: float = float(i) / float(fade_n)
		# 等功率交叉淡化：线性淡化在接缝处会有 -3dB 的凹陷
		var a: float = sqrt(1.0 - w)
		var b: float = sqrt(w)
		out[i] = raw[i] * a + raw[body + i] * b

	var stream := _to_stream(out, 0.5)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = body
	return stream

# 脚步声 v2：三层。
#   1) 鞋跟落地冲击 —— 低频，极短，是"重量"
#   2) 鞋底摩擦 —— 带通噪声，比冲击长一点，是"材质"
#   3) 裤脚摩擦 —— 极轻的高频噪声，是"人"
# v1 只有 1+2，而且噪声是全频白噪，听起来像踩碎纸。
#
# 盲人穿软底鞋，脚步声在他自己耳朵里其实很轻——重点不是"啪嗒啪嗒"，
# 是让玩家知道"这一步迈出去多远"。
static func build_footstep(hard: bool, kind: StringName = &"hard") -> AudioStreamWAV:
	_ensure_table()
	var dur: float = 0.20 if hard else 0.13
	if kind == &"water":
		dur = 0.34
	var count := int(SAMPLE_RATE * dur)
	var samples := PackedFloat32Array(); samples.resize(count)
	var base: float = 82.0 if hard else 126.0
	var thump_tau: float = 0.026 if hard else 0.017
	var scuff_tau: float = 0.055 if hard else 0.034
	# 材质档决定基础音色：
	#   hard  水泥/瓷砖——脆，高频多，鞋底敲击感明确
	#   soft  地毯/木——闷，低频占主导，几乎没有 2kHz 以上
	#   water 积水——溅开的水膜 + 气泡，高频瞬态特别亮但极短
	var bright: float = 1.0
	var thump_gain: float = 1.0
	if kind == &"soft":
		bright = 0.30
		thump_gain = 1.15
	elif kind == &"water":
		bright = 1.8
		thump_gain = 0.75
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s|%d" % [kind, 1 if hard else 0])
	# 摩擦噪声的一阶低通状态：全频白噪太"嘶"，压掉 4kHz 以上更像布/橡胶
	var lp := 0.0
	var lp_coef: float = 0.62 if kind != &"water" else 0.86
	var max_abs: float = 0.0001
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		# 1) 冲击：基频 + 二次谐波，快速衰减
		var thump: float = (sin(TAU * base * t) * 0.62 + sin(TAU * base * 2.35 * t) * 0.20) \
			* exp(-t / thump_tau) * thump_gain
		# 2) 摩擦：噪声经一阶低通，起音稍慢（接触后才有滑移）
		var white: float = rng.randf_range(-1.0, 1.0)
		lp = lp * lp_coef + white * (1.0 - lp_coef)
		var scuff_env: float = exp(-t / scuff_tau) * minf(t / 0.006, 1.0)
		var scuff: float = lp * scuff_env * (0.30 if hard else 0.24) * bright
		# 3) 裤脚：极轻的高频，只在重踏时明显
		var cloth: float = white * exp(-t / 0.10) * (0.055 if hard else 0.030) * bright
		var v: float = thump + scuff + cloth
		if kind == &"water":
			# 水膜破裂：极短的高频"啪"，比鞋底声亮一个八度
			v += white * exp(-t / 0.007) * 0.42
			# 气泡：0.06–0.22s 之间的低频调制，这是"水"而不是"湿地面"的关键
			var bt: float = t - 0.05
			if bt > 0.0 and bt < 0.22:
				v += sin(TAU * (680.0 - 1400.0 * bt) * bt) * exp(-bt / 0.06) * 0.16
		samples[i] = v * (0.60 if hard else 0.42)
		var av: float = absf(samples[i])
		if av > max_abs:
			max_abs = av
	var fade_n: int = min(int(0.01 * float(SAMPLE_RATE)), count)
	for i in range(fade_n):
		samples[count - fade_n + i] *= 1.0 - float(i) / float(fade_n)
	return _to_stream(samples, 0.62)

# 撞墙 / 撞到硬物：一记闷响 + 一层骨头传导的低频。
# 之前撞墙只有一句文字，完全没有声音——这是最不该缺的一个。
static func build_impact(severity: float = 1.0) -> AudioStreamWAV:
	_ensure_table()
	var dur: float = 0.55
	var count := int(SAMPLE_RATE * dur)
	var samples := PackedFloat32Array(); samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x1A9C
	var lp := 0.0
	var max_abs: float = 0.0001
	var sev: float = clampf(severity, 0.2, 1.0)
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		# 主冲击：44Hz 极低频，几乎只是"咚"一下的胸腔感
		var body: float = sin(TAU * 44.0 * t) * exp(-t / 0.075)
		# 墙体本身的短促共振
		var wall: float = (sin(TAU * 138.0 * t) * 0.42 + sin(TAU * 291.0 * t) * 0.22) \
			* exp(-t / 0.055)
		# 接触噪声
		var white: float = rng.randf_range(-1.0, 1.0)
		lp = lp * 0.55 + white * 0.45
		var grit: float = lp * exp(-t / 0.028) * 0.34
		# 骨头传导：220Hz 附近的持续余震，这是"撞到的是自己"的感觉
		var bone: float = sin(TAU * 213.0 * t) * exp(-t / 0.19) * 0.13
		var v: float = (body * 0.85 + wall + grit + bone) * sev
		samples[i] = v
		var av: float = absf(v)
		if av > max_abs:
			max_abs = av
	var fade_n: int = min(int(0.03 * float(SAMPLE_RATE)), count)
	for i in range(fade_n):
		samples[count - fade_n + i] *= 1.0 - float(i) / float(fade_n)
	return _to_stream(samples, 0.72 / max_abs)

# 绊倒 / 摔倒：撞击 + 衣物摩擦 + 一段拖长的、不体面的滑动。
# 比撞墙长得多，因为摔倒是一个持续过程，不是一瞬间。
static func build_trip() -> AudioStreamWAV:
	_ensure_table()
	var dur: float = 1.15
	var count := int(SAMPLE_RATE * dur)
	var samples := PackedFloat32Array(); samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x2B7E
	var lp := 0.0
	var max_abs: float = 0.0001
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		# 第一下：膝盖/手掌着地
		var hit1: float = sin(TAU * 51.0 * t) * exp(-t / 0.09) * 0.9
		var hit1b: float = sin(TAU * 172.0 * t) * exp(-t / 0.045) * 0.35
		# 第二下：身体完全倒下（0.28s 后），更闷更重
		var t2: float = t - 0.28
		var hit2: float = 0.0
		if t2 > 0.0:
			hit2 = sin(TAU * 39.0 * t2) * exp(-t2 / 0.13) * 0.75
		# 衣物/地面摩擦：持续到 0.9s，慢慢消失
		var white: float = rng.randf_range(-1.0, 1.0)
		lp = lp * 0.70 + white * 0.30
		var scuff: float = lp * minf(t / 0.05, 1.0) * maxf(0.0, 1.0 - t / 0.95) * 0.22
		var v: float = hit1 + hit1b + hit2 + scuff
		samples[i] = v
		var av: float = absf(v)
		if av > max_abs:
			max_abs = av
	var fade_n: int = min(int(0.05 * float(SAMPLE_RATE)), count)
	for i in range(fade_n):
		samples[count - fade_n + i] *= 1.0 - float(i) / float(fade_n)
	return _to_stream(samples, 0.70 / max_abs)

# 摸读：指腹在凸起字/盲文牌上滑过。
# 这是"停下来读"这件事唯一的声音证据，很短很轻，但玩家需要它来确认"我摸到了"。
static func build_touch_read() -> AudioStreamWAV:
	_ensure_table()
	var dur: float = 0.34
	var count := int(SAMPLE_RATE * dur)
	var samples := PackedFloat32Array(); samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x6C31
	var lp := 0.0
	var max_abs: float = 0.0001
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var white: float = rng.randf_range(-1.0, 1.0)
		# 指尖摩擦是高频细碎的，但被皮肤滤过，所以不是"嘶"而是"沙"
		lp = lp * 0.42 + white * 0.58
		# 颗粒感：用手指在凸点上跳动制造 30Hz 的振幅调制
		var grain: float = 1.0 - 0.45 * (0.5 + 0.5 * sin(TAU * 31.0 * t))
		var env: float = minf(t / 0.03, 1.0) * maxf(0.0, 1.0 - t / dur)
		var v: float = lp * env * grain * 0.55
		samples[i] = v
		var av: float = absf(v)
		if av > max_abs:
			max_abs = av
	return _to_stream(samples, 0.30 / max_abs)

# 心跳：低血 / 头晕时的生理反馈。
# 一次两下（lub-dub），间隔 0.26s，第二下略轻——这是真实心音的节奏。
static func build_heartbeat() -> AudioStreamWAV:
	_ensure_table()
	var dur: float = 0.72
	var count := int(SAMPLE_RATE * dur)
	var samples := PackedFloat32Array(); samples.resize(count)
	var max_abs: float = 0.0001
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var v: float = 0.0
		# lub：心室收缩
		v += sin(TAU * 46.0 * t) * exp(-t / 0.055) * 0.95
		v += sin(TAU * 92.0 * t) * exp(-t / 0.030) * 0.22
		# dub：瓣膜关闭
		var t2: float = t - 0.26
		if t2 > 0.0:
			v += sin(TAU * 54.0 * t2) * exp(-t2 / 0.045) * 0.62
			v += sin(TAU * 108.0 * t2) * exp(-t2 / 0.024) * 0.15
		samples[i] = v
		var av: float = absf(v)
		if av > max_abs:
			max_abs = av
	var fade_n: int = min(int(0.02 * float(SAMPLE_RATE)), count)
	for i in range(fade_n):
		samples[count - fade_n + i] *= 1.0 - float(i) / float(fade_n)
	return _to_stream(samples, 0.60 / max_abs)

# 呼吸：鼻息。吸气短而清，呼气长而浊（带一点声带振动）。
static func build_breath(inhale: bool) -> AudioStreamWAV:
	_ensure_table()
	var dur: float = 0.85 if inhale else 1.25
	var count := int(SAMPLE_RATE * dur)
	var samples := PackedFloat32Array(); samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x4F2A if inhale else 0x4F2B
	# 两段串联低通：鼻息是窄带噪声，不是全频白噪
	var lp1 := 0.0
	var lp2 := 0.0
	var max_abs: float = 0.0001
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var u: float = t / dur
		var white: float = rng.randf_range(-1.0, 1.0)
		var coef: float = 0.30 if inhale else 0.20
		lp1 = lp1 * (1.0 - coef) + white * coef
		lp2 = lp2 * 0.55 + lp1 * 0.45
		# 包络：吸气快起慢收，呼气慢起更慢收
		var env: float = 0.0
		if inhale:
			env = sin(PI * clampf(u, 0.0, 1.0)) * 0.9
			env *= 1.0 - 0.35 * u
		else:
			env = sin(PI * pow(clampf(u, 0.0, 1.0), 0.72)) * 1.0
			# 呼气带一点声带振动（浊音），低频调制
			env *= 1.0 + 0.12 * sin(TAU * 118.0 * t)
		var v: float = lp2 * env
		samples[i] = v
		var av: float = absf(v)
		if av > max_abs:
			max_abs = av
	return _to_stream(samples, 0.26 / max_abs)

# 金属门把手 / 锁芯转动：两声短促的金属摩擦，带一点"咬合"。
static func build_latch() -> AudioStreamWAV:
	_ensure_table()
	var dur: float = 0.42
	var count := int(SAMPLE_RATE * dur)
	var samples := PackedFloat32Array(); samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x9D42
	var max_abs: float = 0.0001
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var v: float = 0.0
		# 第一声：锁舌缩回
		v += (sin(TAU * 1480.0 * t) * 0.5 + sin(TAU * 2360.0 * t) * 0.28) * exp(-t / 0.018)
		v += rng.randf_range(-1.0, 1.0) * exp(-t / 0.006) * 0.30
		# 第二声：门闩脱开（0.11s 后）
		var t2: float = t - 0.11
		if t2 > 0.0:
			v += (sin(TAU * 920.0 * t2) * 0.42 + sin(TAU * 1740.0 * t2) * 0.20) \
				* exp(-t2 / 0.024)
			v += rng.randf_range(-1.0, 1.0) * exp(-t2 / 0.008) * 0.22
		samples[i] = v
		var av: float = absf(v)
		if av > max_abs:
			max_abs = av
	return _to_stream(samples, 0.42 / max_abs)

# 耳鸣：头部受伤后持续的高频细线。
#
# 为什么不用"把音量调小"来表达听力下降：调小只是像有人拧了旋钮，
# 那是设备故障，不是身体。耳鸣是**身体自己在响**——玩家会本能地
# 意识到"我的耳朵出问题了"，而不是"游戏音量变小了"。
#
# 4180Hz 不是随便选的：这是人耳最敏感的频段之一（外耳道共振在 3-4kHz），
# 同一个电平下，这个频率比 1kHz 听起来响得多。
static func build_tinnitus(seconds: float = 3.0) -> AudioStreamWAV:
	_ensure_table()
	var count := int(seconds * float(SAMPLE_RATE))
	var samples := PackedFloat32Array(); samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x71A0
	var table := _sin_table
	var ph1 := 0.0
	var ph2 := 0.0
	var inc1: float = 4180.0 * float(TABLE_SIZE) / float(SAMPLE_RATE)
	var inc2: float = 6290.0 * float(TABLE_SIZE) / float(SAMPLE_RATE)
	var table_f: float = float(TABLE_SIZE)
	# 极慢的振幅起伏：完全恒定的正弦听起来像设备音，微微起伏才像"身体"
	var lfo_ph := 0.0
	var lfo_inc: float = 0.35 * float(TABLE_SIZE) / float(SAMPLE_RATE)
	for i in range(count):
		ph1 += inc1
		if ph1 >= table_f:
			ph1 -= table_f
		ph2 += inc2
		if ph2 >= table_f:
			ph2 -= table_f
		lfo_ph += lfo_inc
		if lfo_ph >= table_f:
			lfo_ph -= table_f
		var i1: int = int(ph1)
		var i2: int = int(ph2)
		var il: int = int(lfo_ph)
		var s1: float = table[i1] + (table[i1 + 1] - table[i1]) * (ph1 - float(i1))
		var s2: float = table[i2] + (table[i2 + 1] - table[i2]) * (ph2 - float(i2))
		var lfo: float = table[il] + (table[il + 1] - table[il]) * (lfo_ph - float(il))
		samples[i] = (s1 * 0.80 + s2 * 0.22) * (0.82 + 0.18 * lfo)
	# 首尾各 0.25s 交叉淡化，保证 loop 无缝
	var fade_n: int = int(0.25 * float(SAMPLE_RATE))
	for i in range(fade_n):
		var w: float = float(i) / float(fade_n)
		var tail: float = samples[count - fade_n + i]
		samples[i] = samples[i] * w + tail * (1.0 - w)
	var body: int = count - fade_n
	var stream := _to_stream(samples.slice(0, body), 0.5)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = body
	return stream

# 死亡音效。五种死法，五个完全不同的声音。
#
# 为什么值得单独做：这是玩家一生只会听到一次的几秒钟，也是他唯一一次
# "知道发生了什么"的机会。之前死亡只有一行字，玩家在黑暗里读一句
# "脚下没有盖子"，然后画面重载——那不像死，像加载失败。
#
# 每种死法的声音结构都不一样，因为死法本身就不一样：
#   vehicle      —— 巨响之后耳鸣。车撞过来时你根本没听见，撞上之后耳朵才开始响。
#   open_manhole —— 风声、下坠、落水。声音越来越远，因为你正在往下掉。
#   live_wire    —— 电流嗡鸣突然中断。触电时肌肉痉挛，你连叫都叫不出来。
#   falling_sign —— 一记重击，然后是金属板长时间的余振。它压着你，你听得见它还在响。
#   fall         —— 短促的落空 + 闷响。最普通的一种，也最常见。
static func build_death(kind: String) -> AudioStreamWAV:
	_ensure_table()
	var dur: float = 2.4
	match kind:
		"vehicle": dur = 2.6
		"open_manhole": dur = 2.5
		"live_wire": dur = 2.0
		"falling_sign": dur = 2.3
		_: dur = 1.7
	var count: int = int(dur * float(SAMPLE_RATE))
	var samples := PackedFloat32Array(); samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("death|" + kind)
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var max_abs: float = 0.0001
	# 共用的低通状态（风声、闷响都靠它）
	var lp1 := 0.0
	var lp2 := 0.0
	var lp3 := 0.0

	for i in range(count):
		var t: float = float(i) * inv_sr
		var v: float = 0.0
		var white: float = rng.randf_range(-1.0, 1.0)

		match kind:
			"vehicle":
				# 冲击：极低频 + 宽频碎裂。这是"金属撞上身体"的瞬间。
				if t < 0.5:
					v += sin(TAU * 38.0 * t) * exp(-t / 0.075) * 1.15
					v += sin(TAU * 71.0 * t) * exp(-t / 0.045) * 0.55
					v += white * exp(-t / 0.022) * 0.85
				# 车身变形：0.05–0.55s 的金属尖叫，非谐波
				if t > 0.05 and t < 0.6:
					var lt: float = t - 0.05
					var e: float = exp(-lt / 0.16)
					v += (sin(TAU * 1120.0 * lt) * 0.18 + sin(TAU * 2340.0 * lt) * 0.12
						+ sin(TAU * 3910.0 * lt) * 0.07) * e
				# 耳鸣：0.35s 后渐起，一直持续到结束。听神经受损的持续音。
				if t > 0.35:
					var rt: float = t - 0.35
					var ramp: float = clampf(rt / 0.5, 0.0, 1.0)
					v += sin(TAU * 4180.0 * t) * 0.10 * ramp
				# 心跳：越来越慢、越来越弱。身体在收尾。
				if t > 0.9:
					var bt: float = fmod(t - 0.9, 0.72)
					if bt < 0.5:
						v += sin(TAU * 44.0 * bt) * exp(-bt / 0.06) * 0.30 \
							* (1.0 - clampf((t - 0.9) / 1.7, 0.0, 1.0))
			"open_manhole":
				# 0–0.18s 落空：脚踩到空气，只有一点风
				if t < 0.2:
					v += white * 0.16 * minf(t / 0.05, 1.0)
				# 0.1–0.62s 下坠：风噪渐强 + 音高下滑的呼啸
				if t > 0.1 and t < 0.68:
					var ft: float = t - 0.1
					var env: float = clampf(ft / 0.22, 0.0, 1.0)
					lp1 = lp1 * 0.86 + white * 0.14
					var sweep: float = 520.0 - 380.0 * clampf(ft / 0.52, 0.0, 1.0)
					v += lp1 * env * 0.55
					v += sin(TAU * sweep * ft) * env * 0.10
				# 0.62s 落水：低频冲击 + 气泡
				if t > 0.6:
					var wt: float = t - 0.6
					v += sin(TAU * 62.0 * wt) * exp(-wt / 0.14) * 0.95
					v += white * exp(-wt / 0.05) * 0.45
					# 气泡：随机间隔的短促上升音，是"水"而不是"地面"的关键
					var bp: float = fmod(wt, 0.11)
					if wt < 0.75:
						v += sin(TAU * (900.0 - 1800.0 * bp) * bp) * exp(-bp / 0.02) * 0.09
					# 水下：一切变闷。这是"声音从很深的地方回来"的物理来源。
					lp2 = lp2 * 0.94 + v * 0.06
					v = v * 0.35 + lp2 * 0.65
			"live_wire":
				# 电流嗡鸣：50Hz 方波感（奇次谐波叠加）+ 高频嘶叫
				if t < 0.42:
					var buzz: float = sin(TAU * 50.0 * t) * 0.5 \
						+ sin(TAU * 150.0 * t) * 0.28 \
						+ sin(TAU * 250.0 * t) * 0.16 \
						+ sin(TAU * 350.0 * t) * 0.09
					# 肌肉痉挛：60Hz 的振幅抖动，听起来像"抖"
					var spasm: float = 1.0 - 0.55 * (0.5 + 0.5 * sin(TAU * 61.0 * t))
					v += buzz * spasm * 0.85
					v += white * 0.10
				# 突然中断（0.42s）——触电的死不是渐弱的，是断的
				if t >= 0.42:
					var at: float = t - 0.42
					v += white * exp(-at / 0.012) * 0.30
					v += sin(TAU * 4180.0 * t) * 0.07 * clampf(at / 0.3, 0.0, 1.0)
			"falling_sign":
				# 一记重击：金属板 + 极低频
				v += sin(TAU * 46.0 * t) * exp(-t / 0.09) * 1.0
				v += white * exp(-t / 0.015) * 0.55
				# 金属板余振：非谐波长尾，这是"一块牌子压在你身上还在响"
				var e2: float = exp(-t / 0.62)
				v += (sin(TAU * 286.0 * t) * 0.30 + sin(TAU * 733.0 * t) * 0.19
					+ sin(TAU * 1591.0 * t) * 0.11 + sin(TAU * 2744.0 * t) * 0.06) * e2
			_:
				# 通用：短促落空 + 闷响
				v += white * exp(-t / 0.09) * 0.30
				if t > 0.18:
					var ht: float = t - 0.18
					v += sin(TAU * 52.0 * ht) * exp(-ht / 0.12) * 0.85
					v += white * exp(-ht / 0.03) * 0.35
				lp3 = lp3 * 0.90 + v * 0.10
				v = v * 0.5 + lp3 * 0.5

		# 尾巴淡出：所有死亡音效都不该"咔"一下结束
		var fade: float = clampf((dur - t) / 0.35, 0.0, 1.0)
		samples[i] = v * fade
		var av: float = absf(samples[i])
		if av > max_abs:
			max_abs = av

	var head: int = min(int(0.002 * float(SAMPLE_RATE)), count)
	for i in range(head):
		samples[i] *= float(i) / float(head)
	return _to_stream(samples, 0.82 / max_abs)

# 车辆行驶循环音。
#
# 这个音效是 2-2 整关的设计基础，之前完全缺失。
#
# 原来四辆车全是静音的。问题在于：如果**所有**车都没声音，"静音车"就不再是
# 威胁，而是这个世界的常态——玩家被撞只会觉得"哦，车撞我了"，
# 而不是"它本来应该有声，这辆没有"。
#
# 真实的恐怖来自对比：你先听见远处有车、判断它在哪条道、决定等不等，
# 然后有一辆从你身后过去，一点声音都没有。
#
# 所以：普通车有声（这个循环音），静音车真的没有。
#
# kind:
#   car     汽油车 —— 低频发动机 + 轮胎滚动
#   scooter 电动车 —— 电机高频啸叫 + 轻轮胎。这一档才是"城市里最安静的车"，
#           也是现实中最危险的一类：它有声，但那个声音太细、太容易被街噪盖住。
static func build_vehicle_loop(kind: StringName = &"car", seconds: float = 2.0) -> AudioStreamWAV:
	_ensure_table()
	# 多生成 30% 用于首尾交叉淡化
	var fade_sec: float = seconds * 0.3
	var total: float = seconds + fade_sec
	var count: int = int(total * float(SAMPLE_RATE))
	var raw := PackedFloat32Array(); raw.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("veh|" + String(kind))

	# 循环体的基频必须落在整数周期上，否则接缝处会有"咔"的相位跳变。
	# 2.0 秒 × 62Hz = 124 个完整周期，正好。
	var is_car: bool = kind == &"car"
	var f_eng: float = 62.0 if is_car else 1780.0
	var lp_a := 0.0
	var lp_b := 0.0
	var max_abs: float = 0.0001
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var white: float = rng.randf_range(-1.0, 1.0)
		var v: float = 0.0
		if is_car:
			# 发动机：基频 + 二次 + 三次谐波，带极慢的转速起伏
			var rpm: float = 1.0 + 0.035 * sin(TAU * 0.5 * t)
			v += sin(TAU * f_eng * t) * 0.55 * rpm
			v += sin(TAU * f_eng * 2.0 * t) * 0.22
			v += sin(TAU * f_eng * 3.0 * t) * 0.10
			# 轮胎：带通噪声（约 900Hz），被路面不平调制
			lp_a = lp_a * 0.72 + white * 0.28
			var road: float = 1.0 + 0.10 * sin(TAU * 2.0 * t) + 0.06 * sin(TAU * 5.0 * t)
			v += lp_a * 0.34 * road
			# 低频路噪：压过路面的"轰"
			lp_b = lp_b * 0.96 + white * 0.04
			v += lp_b * 1.6
		else:
			# 电机啸叫：高频窄带，这是电动车唯一的声音，也是它"听不清"的原因——
			# 高频在空气里衰减快，隔一条车道就没了。
			var whine: float = 0.35 + 0.10 * sin(TAU * 0.5 * t)
			v += sin(TAU * f_eng * t) * whine
			v += sin(TAU * f_eng * 1.5 * t) * 0.12
			# 轮胎：比汽车轻得多
			lp_a = lp_a * 0.55 + white * 0.45
			v += lp_a * 0.20
			lp_b = lp_b * 0.93 + white * 0.07
			v += lp_b * 0.55
		raw[i] = v
		var av: float = absf(v)
		if av > max_abs:
			max_abs = av

	# 归一化 + 等功率首尾交叉淡化
	var body: int = int(seconds * float(SAMPLE_RATE))
	var fade_n: int = count - body
	var out := PackedFloat32Array(); out.resize(body)
	for i in range(body):
		out[i] = raw[i] / max_abs
	for i in range(fade_n):
		if i >= body:
			break
		var w: float = float(i) / float(fade_n)
		out[i] = (raw[i] * sqrt(1.0 - w) + raw[body + i] * sqrt(w)) / max_abs

	var stream := _to_stream(out, 0.42)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = body
	return stream

# 到达出口。不是"胜利号角"——主角是盲人，他不知道"通关了"，他只是到了。
# 一声手拍在栏杆/门框上的实响，尾巴比平常长一点：因为前面开阔了，回声变远。
static func build_arrival() -> AudioStreamWAV:
	_ensure_table()
	var dur := 1.6
	var count := int(dur * float(SAMPLE_RATE))
	var samples := PackedFloat32Array(); samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xA221
	var max_abs: float = 0.0001
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		# 手掌拍在金属上：低频冲击 + 中频板振 + 一点皮肉接触的噪声
		var v: float = sin(TAU * 118.0 * t) * exp(-t / 0.075) * 0.75
		v += (sin(TAU * 402.0 * t) * 0.32 + sin(TAU * 947.0 * t) * 0.18
			+ sin(TAU * 1731.0 * t) * 0.09) * exp(-t / 0.42)
		v += rng.randf_range(-1.0, 1.0) * exp(-t / 0.014) * 0.30
		samples[i] = v
		var av: float = absf(v)
		if av > max_abs:
			max_abs = av
	var fade_n: int = min(int(0.10 * float(SAMPLE_RATE)), count)
	for i in range(fade_n):
		samples[count - fade_n + i] *= 1.0 - float(i) / float(fade_n)
	return _to_stream(samples, 0.66 / max_abs)

# 共鸣锁的进度音。
#
# 这是整个游戏里最"无障碍"的一个设计决定：
# 序列锁要求玩家按顺序敲，如果进度只写在屏幕上，那对一个看不见的人来说
# 这个谜题就是不可解的。所以进度必须用**音高**编码——敲对第一步是低音，
# 第二步高一点，第三步更高。玩家不需要看，他数得出来。
#
# 音色选音叉而不是金属：金属的噪声成分太多，音高不够明确，
# 差半个八度听不出来。音叉只有一个干净的基频和八度泛音，音高是绝对的。
static func build_lock_tone() -> AudioStreamWAV:
	_ensure_table()
	var dur := 0.62
	var count := int(dur * float(SAMPLE_RATE))
	var samples := PackedFloat32Array(); samples.resize(count)
	var f := 660.0   # 基准音；实际音高由播放时的 pitch_scale 决定
	var max_abs: float = 0.0001
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		# 音叉：基频 + 极弱的十二度泛音（3×），没有其他成分
		var v: float = sin(TAU * f * t) * exp(-t / 0.26)
		v += sin(TAU * f * 3.0 * t) * 0.12 * exp(-t / 0.10)
		# 起音 3ms：音叉被敲响是"叮"，不是"啪"，起音要软
		v *= minf(t / 0.003, 1.0)
		samples[i] = v
		var av: float = absf(v)
		if av > max_abs:
			max_abs = av
	var fade_n: int = min(int(0.06 * float(SAMPLE_RATE)), count)
	for i in range(fade_n):
		samples[count - fade_n + i] *= 1.0 - float(i) / float(fade_n)
	return _to_stream(samples, 0.60 / max_abs)

# 操作失败：短促的下行低音。
#
# 为什么失败要有声音：这个游戏里玩家在摸黑，如果"敲错了"只有一行字浮出来，
# 他很可能会以为"这一下没敲中"而不是"我敲错了"。两者需要的反应完全不同。
# 下行 = 否定，这是跨文化的听觉直觉，不需要学习。
static func build_deny() -> AudioStreamWAV:
	_ensure_table()
	var dur := 0.42
	var count := int(dur * float(SAMPLE_RATE))
	var samples := PackedFloat32Array(); samples.resize(count)
	var ph := 0.0
	var max_abs: float = 0.0001
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		# 频率从 330 滑到 165（正好一个八度），下滑本身就是"不行"的语义
		var f: float = 330.0 - 165.0 * clampf(t / 0.28, 0.0, 1.0)
		ph += TAU * f / float(SAMPLE_RATE)
		var v: float = sin(ph) * exp(-t / 0.14) * minf(t / 0.006, 1.0)
		# 加一层方波感：纯正弦太"温柔"，听起来不像拒绝
		v += sin(ph * 3.0) * 0.18 * exp(-t / 0.07)
		samples[i] = v
		var av: float = absf(v)
		if av > max_abs:
			max_abs = av
	var fade_n: int = min(int(0.05 * float(SAMPLE_RATE)), count)
	for i in range(fade_n):
		samples[count - fade_n + i] *= 1.0 - float(i) / float(fade_n)
	return _to_stream(samples, 0.52 / max_abs)

static func _to_stream(samples: PackedFloat32Array, scale: float) -> AudioStreamWAV:
	var count := samples.size()
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		data.encode_s16(i * 2, int(clampf(samples[i] * scale, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = data
	return stream
