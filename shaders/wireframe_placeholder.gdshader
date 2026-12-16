// 占位 Shader：第一阶段实际使用 ImmediateMesh 线框几何，不依赖本文件。
// 林绘澄的 Wireframe / EchoPulse / Reveal / Vibration / MagneticVector / GeometricUI
// 六个 Shader 本体到位后按此接口替换即可，玩法逻辑不用改。

shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled;

uniform vec4 u_line_color : source_color = vec4(0.16, 0.22, 0.25, 1.0);
uniform vec4 u_sonar_color : source_color = vec4(0.29, 0.62, 0.71, 1.0);
uniform float u_brightness = 1.0;
uniform float u_visibility = 0.12;
uniform float u_ripple_speed = 4.5;
uniform float u_ripple_radius = -1.0;
uniform vec3 u_strike_origin = vec3(0.0);

void fragment() {
	ALBEDO = u_line_color.rgb;
	ALPHA = clamp(u_line_color.a * u_brightness * (0.5 + u_visibility), 0.0, 1.0);
}
