// THE LAST AXIOM — darkwire_outline.gdshader（Wireframe Outline，P0 地基）
// 依据：美术方向简报 + 参考图（黑底细线框建筑）。渲染管线 gl_compatibility。
//
// 用途：贴在世界几何体上的线框描边材质。视线掠射角（fresnel）出轮廓线 +
//       三平面网格线（可开）模拟建筑结构线。未感知区域线框并入黑暗，感知时显影。
// 不依赖后处理深度/法线 buffer，工程线拿到即可用；后续若要更精确的屏幕空间
// Sobel 边缘，可在此基础上替换为 RendererFeature 版本，uniform 接口保持不变。
//
// 硬约束：结构线不发光（emissive 仅感知色由 echo/reveal 提供）；色相不参与材质身份；
//         线密度随距离衰减、远处湮入 #030405；未探索融入黑暗。

shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded;

// === 线框基础色（来自 TlaVisualConfig：wire_dim / wire_lit）===
uniform vec4 u_wire_dim : source_color = vec4(0.16, 0.22, 0.25, 1.0);
uniform vec4 u_wire_lit : source_color = vec4(0.38, 0.66, 0.76, 1.0);
uniform vec3 u_clear_color : source_color = vec3(0.012, 0.016, 0.020); // #030405

// === 轮廓线 ===
uniform float u_outline_width = 0.55;   // 掠射轮廓锐度（越小线越细）；0..1
uniform float u_grid_scale = 0.0;       // 结构网格线密度（0=关闭）；世界单位
uniform float u_grid_width = 0.03;      // 网格线宽（世界单位比例）

// === 显影/可见度（由 reveal 或脚本驱动）===
uniform float u_visibility = 0.12;      // 未感知线框可见度 0..1（dark_visibility）
uniform float u_reveal = 0.0;           // 感知显影强度 0..1；0=融入黑暗，1=完全显影

// === 距离衰减 ===
uniform float u_fade_start = 18.0;      // 开始衰减距离（米）
uniform float u_fade_end = 42.0;        // 完全湮入黑暗距离（米）

varying vec3 v_world_pos;
varying vec3 v_world_normal;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// 掠射角轮廓：视线越垂直于法线（边缘）越亮
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	float facing = abs(dot(normalize(v_world_normal), view_dir));
	float rim = 1.0 - pow(clamp(facing, 0.0, 1.0), max(u_outline_width, 0.05));
	rim = smoothstep(0.55, 1.0, rim);

	// 三平面结构网格线（按世界坐标，给建筑"线框感"）
	float grid = 0.0;
	if (u_grid_scale > 0.0) {
		vec3 g = abs(fract(v_world_pos * u_grid_scale) - 0.5);
		float line = 1.0 - smoothstep(0.0, max(u_grid_width, 0.005), min(min(g.x, g.y), g.z));
		// 只在掠射处显网格，避免正面糊满线
		grid = line * (1.0 - facing) * 0.8;
	}

	float wire = clamp(max(rim, grid), 0.0, 1.0);

	// 显影：未感知时只有极弱可见度，感知时拉满
	float vis = mix(u_visibility, 1.0, clamp(u_reveal, 0.0, 1.0));
	wire *= vis;

	// 距离衰减：远处湮入 clear_color
	float dist = distance(v_world_pos, CAMERA_POSITION_WORLD);
	float dist_fade = 1.0 - smoothstep(u_fade_start, u_fade_end, dist);
	wire *= dist_fade;

	// 颜色：未显影偏 wire_dim，显影偏 wire_lit
	vec3 line_color = mix(u_wire_dim.rgb, u_wire_lit.rgb, clamp(u_reveal, 0.0, 1.0));

	// 结构线本体不发发光；用 ALBEDO 表现线，其余部分为暗场底色
	vec3 base = mix(u_clear_color, line_color, wire);
	ALBEDO = base;
	ALPHA = 1.0;
	EMISSION = vec3(0.0);
}
