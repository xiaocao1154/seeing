// THE LAST AXIOM — darkwire_reveal.gdshader（Reveal，P1 显影/淡出）
// 依据：美术方向简报 + 参考图（未探索融入黑暗、感知时短暂显影、感知后淡出）。
// 渲染管线 gl_compatibility。依赖 outline（提供线框载体），本 shader 计算显影强度。
//
// 机制：物体被声波扫过时显影 → 保持 u_reveal_hold → 按 u_reveal_fade 淡出回黑暗。
//       未探索区域 alpha≈0（融入 #030405），无常亮小地图、无探索记忆。
// 由脚本把每次敲击写入最近 N 个脉冲（位置/时刻），shader 取最大显影值。

shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded;

// === 显影色（来自 TlaVisualConfig wire_lit / clear_color）===
uniform vec4 u_wire_color : source_color = vec4(0.38, 0.66, 0.76, 1.0);
uniform vec3 u_clear_color : source_color = vec3(0.012, 0.016, 0.020);

// === 脉冲接口（脚本传入最近若干次敲击）===
uniform vec3 u_pulse_origins[4];     // 脉冲中心（无默认，脚本设）
uniform float u_pulse_times[4];      // 脉冲触发时刻（无默认，脚本设）
uniform int u_pulse_count = 0;       // 有效脉冲数
uniform float u_time = 0.0;          // 当前时间（秒，脚本每帧更新）
uniform float u_wave_speed = 4.5;    // 波前速度 m/s

// === 显影主控（与 darkwire_outline.u_reveal 同语义、同范围 0..1）===
// 0 = 完全融入黑暗（未探索）；1 = 完全显影。工程线可用同一个 reveal 参数同时驱动
// 本 shader 与 outline：把脚本算出的 0..1 值写入两者即可。
// 默认 -1 = 自动模式：由下方脉冲数组自行计算显影强度（无脚本驱动时使用）。
uniform float u_reveal = -1.0;       // -1=内部脉冲计算；0..1=脚本覆盖

// === 显影时序（仅自动模式使用）===
uniform float u_expand_time = 1.2;   // 波前扫过用时（s）
uniform float u_hold = 0.6;          // 显影保持（s）
uniform float u_fade = 0.8;          // 淡出（s）
uniform float u_base_visibility = 0.0; // 未显影可见度（0=纯黑，建议给 outline 用 0.12）

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// 单个脉冲对某点的显影强度：波前到达 → 保持 → 淡出
float pulse_reveal(vec3 wp, vec3 origin, float t_trigger) {
	float d = distance(wp.xz, origin.xz);
	float arrive = d / max(u_wave_speed, 0.1);      // 波前到达该点的时刻偏移
	float local = u_time - t_trigger - arrive;       // 相对波前到达的时间
	if (local < 0.0) { return 0.0; }                 // 波未到，仍黑暗
	if (local < u_expand_time) { return 1.0; }       // 波扫过，完全显影
	if (local < u_expand_time + u_hold) { return 1.0; } // 保持
	float k = (local - u_expand_time - u_hold) / max(u_fade, 0.01);
	return 1.0 - clamp(k, 0.0, 1.0);                 // 淡出，末端归 0
}

void fragment() {
	float reveal = u_reveal;
	// 自动模式（u_reveal<0）：由脉冲数组计算显影强度
	if (reveal < 0.0) {
		reveal = 0.0;
		for (int i = 0; i < 4; i++) {
			if (i >= u_pulse_count) { break; }
			reveal = max(reveal, pulse_reveal(v_world_pos, u_pulse_origins[i], u_pulse_times[i]));
		}
	}
	reveal = clamp(reveal, 0.0, 1.0); // 与 outline.u_reveal 同语义：0黑暗 → 1显影

	// 显影强度 = 基础可见度 → 完全显影
	float vis = mix(u_base_visibility, 1.0, reveal);
	vec3 col = mix(u_clear_color, u_wire_color.rgb, reveal * vis);

	ALBEDO = mix(u_clear_color, col, vis);
	// 显影部分用微弱 emission 表现"短暂发亮"，未显影完全不发亮
	EMISSION = u_wire_color.rgb * reveal * 0.25;
	ALPHA = 1.0;
}
