// THE LAST AXIOM — darkwire_ui.gdshader（Geometric UI，P2 主菜单几何符号）
// 依据：美术方向简报 + 参考图（黑底细边框 + 中央几何符号：同心圆/节点/连线/感知核心）。
// 2D canvas_item shader，画在主菜单中央的 TextureRect/ColorRect 上。
//
// 纯自创几何符号，非宗教符号：同心圆 + 辐射连线 + 节点 + 冷青感知核心 + 暖金底核。
// 缓慢克制动画；细线不发光过曝；色相只做语义点睛（冷青感知/暖金目标）。

shader_type canvas_item;
render_mode blend_mix;

uniform vec4 u_line_color : source_color = vec4(0.66, 0.72, 0.78, 1.0);   // 细线冷灰
uniform vec4 u_core_cyan : source_color = vec4(0.290, 0.624, 0.710, 1.0); // 感知核心青蓝 #4A9FB5
uniform vec4 u_core_gold : source_color = vec4(0.784, 0.635, 0.290, 1.0); // 目标核心暖金 #C8A24A
uniform float u_time = 0.0;          // 秒，脚本每帧 update
uniform float u_line_width = 0.004;  // 线宽（UV 比例）
uniform float u_ring_count = 3.0;    // 同心圆数
uniform float u_spokes = 6.0;        // 辐射连线数
uniform float u_rotation_speed = 0.06; // 极缓慢旋转
uniform float u_pulse_speed = 1.2;   // 核心呼吸速度

// 到中心的距离与角度
float ring_line(float r, float radius, float w) {
	return 1.0 - smoothstep(0.0, w, abs(r - radius));
}

void fragment() {
	vec2 p = UV - vec2(0.5);
	p.x *= (1.0 / max(1.0, TEXTURE_PIXEL_SIZE.y / max(TEXTURE_PIXEL_SIZE.x, 0.0001))); // 保圆
	float r = length(p);
	float ang = atan(p.y, p.x);

	float alpha = 0.0;
	vec3 col = u_line_color.rgb;

	// 同心圆（缓慢旋转不影响圆，但呼吸缩放）
	float breathe = 1.0 + 0.03 * sin(u_time * u_pulse_speed);
	for (int i = 0; i < 5; i++) {
		if (float(i) >= u_ring_count) { break; }
		float radius = (0.12 + float(i) * 0.11) * breathe;
		alpha = max(alpha, ring_line(r, radius, u_line_width));
	}

	// 辐射连线（极缓慢旋转）。末端必须随 breathe 一起缩放，
	// 否则呼吸收缩时最外圈半径变小、辐条却仍画到 0.45，会穿出圆环。
	float rot = u_time * u_rotation_speed;
	float sector = 6.2831853 / max(u_spokes, 1.0);
	float a = mod(ang + rot, sector);
	a = abs(a - sector * 0.5);
	float spoke = (1.0 - smoothstep(0.0, 0.02, a)) * step(0.1, r) * (1.0 - step(0.45 * breathe, r));
	alpha = max(alpha, spoke * 0.7);

	// 顶部感知核心（青蓝点）：位于正上方
	vec2 core_pos = vec2(0.0, 0.32);
	float cd = distance(p, core_pos);
	float core = 1.0 - smoothstep(0.0, 0.035, cd);
	float core_glow = (1.0 - smoothstep(0.0, 0.08, cd)) * 0.35;
	float cpulse = 0.8 + 0.2 * sin(u_time * u_pulse_speed * 2.0);
	alpha = max(alpha, core);
	col = mix(col, u_core_cyan.rgb, clamp(core + core_glow, 0.0, 1.0) * cpulse);

	// 底部目标核心（暖金几何核）
	vec2 gold_pos = vec2(0.0, -0.32);
	float gd = distance(p, gold_pos);
	float gold = 1.0 - smoothstep(0.0, 0.03, gd);
	alpha = max(alpha, gold);
	col = mix(col, u_core_gold.rgb, gold);

	// 节点（同心圆与辐射线交点的小圆点）
	for (int i = 0; i < 6; i++) {
		if (float(i) >= u_spokes) { break; }
		float a2 = float(i) / max(u_spokes, 1.0) * 6.2831853 + rot;
		vec2 node = vec2(cos(a2), sin(a2)) * 0.34;
		float nd = distance(p, node);
		alpha = max(alpha, (1.0 - smoothstep(0.0, 0.02, nd)) * 0.85);
	}

	alpha = clamp(alpha, 0.0, 1.0);
	COLOR = vec4(col, alpha);
}
