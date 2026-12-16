// THE LAST AXIOM — darkwire_echo.gdshader（Echo Pulse，P0 核心机制）
// 渲染管线 gl_compatibility。
//
// v2：从"若干条等亮度同心环"改成**波列**。
// 旧的画法是雷达/CG 逻辑：三条环、亮度一样、间距固定、中间一个常亮光球。
// 水面的波纹不是这样——它是一列从波前往内拖尾的波峰，振幅向内指数衰减，
// 相邻波峰隔一个波长，整体振幅还随半径按 1/(1+kr) 下降（能量摊在越来越长的圆周上）。
// 改完之后波前最亮、身后迅速归于平静，读起来才像水，而不是像扫描线。
//
// v3：按"特效堆叠太多"做减法。删掉常驻柔光晕、噪点抖动和独立回程波几何体，
// 一道波里只留：波前拖尾 + 一个撞击点短闪 + 碰壁收缩环 + 重敲近场洗白。
// 同类信息只画一次——加法混合下多画一遍就是多一层白。
//
// 语义色固定青蓝，不参与材质身份；材质身份由环距/波速/抖动编码。

shader_type spatial;
render_mode blend_add, depth_draw_never, cull_back, unshaded;

// === 核心接口（探测杆敲击点 / 波前状态）===
uniform vec3 u_origin = vec3(0.0);          // 敲击点世界坐标
uniform float u_current_radius = 0.0;       // 当前波前半径（米）
uniform float u_max_radius = 6.0;           // 最大半径
uniform float u_remaining_life = 1.0;       // 剩余寿命（秒）
uniform float u_total_life = 1.0;           // 总寿命
uniform float u_strength = 1.0;             // 强度（重敲 > 轻敲）

// === 承载平面朝向（支持任意朝向：地面/墙面/天花）===
uniform vec3 u_plane_normal = vec3(0.0, 1.0, 0.0);

// === 青蓝语义色 ===
uniform vec4 u_sonar_color : source_color = vec4(0.290, 0.624, 0.710, 1.0); // #4A9FB5
uniform vec4 u_sonar_highlight : source_color = vec4(0.498, 0.769, 0.808, 1.0); // #7FC4CE

// === 波列参数（材质身份靠这三个）===
uniform float u_ring_width = 0.18;      // 材质环距基准，波长 = width * 2.4
uniform float u_ring_count = 3.0;       // 拖尾长度倍率，越大拖得越远
uniform float u_core_radius = 0.25;     // 撞击点闪光半径（米）
uniform float u_halo_strength = 0.35;   // 撞击点的边缘柔化程度（不再是单独一层光晕）
uniform float u_decay_power = 1.3;      // 寿命衰减曲线
uniform float u_fade_distance = 30.0;   // 远距离衰减起点（米）
uniform float u_saturation = 0.0;       // 回响饱和度（糊视野用，0..10）

uniform vec3 u_collision_points[4];     // 最多 4 个碰撞反馈点
uniform int u_collision_count = 0;
uniform float u_echo_return = 0.0;      // 反弹回波进度 0..1

// 近场过曝半径（米）：重敲时 > 0。圈内波列被洗白，只剩一片平光。
uniform float u_blind_radius = 0.0;
// 环缘扰动（米）：只有水面用，让波峰沿圆周起伏。
uniform float u_ring_jitter = 0.0;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// 平面内到原点的距离：把 3D 偏移投影到平面（去掉法线分量），支持任意朝向。
float planar_dist(vec3 wp, vec3 origin, vec3 n) {
	vec3 rel = wp - origin;
	return length(rel - n * dot(rel, n));
}

void fragment() {
	vec3 n = normalize(u_plane_normal);
	float d = planar_dist(v_world_pos, u_origin, n);

	// 近场过曝：1 = 完全被洗白（原点附近），0 = 不受影响
	float blind = 0.0;
	if (u_blind_radius > 0.0) {
		blind = 1.0 - smoothstep(u_blind_radius * 0.55, u_blind_radius, d);
	}

	// 环缘扰动：沿圆周方向做低频正弦起伏，读起来像水面波光
	if (u_ring_jitter > 0.0) {
		vec3 rel = v_world_pos - u_origin;
		vec3 planar = rel - n * dot(rel, n);
		float ang = atan(planar.z, planar.x);
		d += sin(ang * 7.0 - u_current_radius * 2.2) * u_ring_jitter;
	}

	// 寿命亮度（末端严格归零）
	float life = u_total_life > 0.0 ? clamp(u_remaining_life / u_total_life, 0.0, 1.0) : 0.0;
	float brightness = pow(life, u_decay_power) * u_strength;
	if (u_remaining_life <= 0.0) { brightness = 0.0; }

	// 撞击点闪光：波一离开就淡掉。旧版是个常亮光球，看起来像"地上放了盏灯"，
	// 这是整幅画面最做作的一处，必须让它随波前走远而消失。
	float flash = clamp(1.0 - u_current_radius / 1.1, 0.0, 1.0);
	float core_w = max(u_core_radius * (0.85 + u_halo_strength * 0.5), 0.05);
	float core = (1.0 - smoothstep(0.0, core_w, d)) * flash * 0.72;

	// === 波列 ===
	// lag > 0 表示这个点在波前之内（已经被扫过）。波前处 crest 最大，
	// 向内每过一个波长再出现一个波峰，振幅按 decay_len 指数衰减。
	float wavelength = max(u_ring_width * 2.4, 0.08);
	float decay_len = max(u_ring_width * 2.0 * max(u_ring_count, 1.0), 0.20);
	float lag = u_current_radius - d;
	float train = 0.0;
	if (lag >= 0.0) {
		float env = exp(-lag / decay_len);
		float crest = 0.5 + 0.5 * cos(lag / wavelength * 6.2831853);
		train = crest * env;
	}
	// 能量守恒：半径越大越淡。用 1/(1+k·r) 而不是线性，避免远处突然"啪"一下没了。
	float radial = 1.0 / (1.0 + u_current_radius * 0.45);
	float rings = train * radial;
	rings *= 1.0 - blind;

	// 碰撞反馈亮点：波前触及表面处的短促高亮。只亮接触点，
	// 不再像旧版那样额外派生一圈独立的回程波。
	float collision = 0.0;
	for (int i = 0; i < 4; i++) {
		if (i >= u_collision_count) { break; }
		float cd = planar_dist(v_world_pos, u_collision_points[i], n);
		collision = max(collision, 1.0 - smoothstep(0.0, wavelength * 0.6, cd));
	}
	collision *= (1.0 - blind) * 0.7;

	// 反弹回波：一圈细波在同一道波内向圆心收缩，不另建几何体
	float echo = 0.0;
	if (u_echo_return > 0.0) {
		float back_r = u_current_radius * (1.0 - u_echo_return);
		echo = 1.0 - smoothstep(0.0, wavelength * 0.30, abs(d - back_r));
		echo *= sin(u_echo_return * 3.14159265) * 0.55;
	}

	// 过曝本身作为一片平光参与合成：盲区是一片没有信息的白，不是一片黑
	float wash = blind * 0.26;

	float energy = max(core, max(rings, max(collision, max(echo, wash))));

	// 距离衰减（远离相机变弱）
	float cam_dist = distance(v_world_pos, CAMERA_POSITION_WORLD);
	float dist_fade = 1.0 - smoothstep(u_fade_distance * 0.5, u_fade_distance, cam_dist);

	// 只留极轻的噪点破除机械感。旧版 8% 的随机亮度在加法混合下
	// 会让整片波列"沙沙"发亮，看起来像特效而不是水。
	float grain = hash21(floor(v_world_pos.xz * 4.0));
	energy *= 0.97 + 0.03 * grain;

	float alpha = energy * brightness * dist_fade;
	// 饱和度高时波纹信息减弱（信息下降非死亡）
	alpha *= 1.0 - clamp(u_saturation / 10.0, 0.0, 1.0) * 0.3;
	alpha = clamp(alpha, 0.0, 1.0);

	vec3 col = mix(u_sonar_color.rgb, u_sonar_highlight.rgb, clamp(core + collision + echo, 0.0, 1.0));
	// 过曝区偏向冷白：一眼就能看出"这里太近了，读不出东西"
	col = mix(col, vec3(0.92, 0.97, 1.0), blind * 0.55);

	// blend_add 的混合因子是 SRC_ALPHA, ONE：输出色会再乘一次 ALPHA。
	// 颜色只乘一次 alpha，ALPHA 固定 1.0，交给 blend_add 做纯加法叠加。
	ALBEDO = col * alpha;
	EMISSION = vec3(0.0);
	ALPHA = 1.0;
}
