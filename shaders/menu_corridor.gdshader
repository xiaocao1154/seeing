shader_type canvas_item;
render_mode unshaded;

float band(float p, float a, float b, float softness) {
	return smoothstep(a, a + softness, p) * (1.0 - smoothstep(b - softness, b, p));
}

void fragment() {
	vec2 p = UV;
	float wall = band(p.y, 0.14, 0.75, 0.007);
	float bay = band(p.x, 0.465, 0.965, 0.06);
	float slots = 0.58 + 0.42 * smoothstep(0.02, 0.61, fract((p.x - 0.44) * 7.4));
	float intensity = 0.019 + wall * bay * slots * (0.12 + 0.69 * exp(-pow((p.x - 0.67) / 0.15, 2.0)));
	intensity -= wall * bay * 0.065 * band(p.y, 0.20, 0.27, 0.008);
	float rails = band(p.y, 0.582, 0.591, 0.002) + band(p.y, 0.63, 0.638, 0.002);
	intensity = mix(intensity, 0.062, rails * 0.91 * smoothstep(0.34, 0.52, p.x));
	float floor_zone = smoothstep(0.745, 0.757, p.y);
	float tile = smoothstep(0.016, 0.043, fract((p.x - 0.68) * (6.0 + (1.0 - p.y) * 29.0)));
	float mortar = smoothstep(0.014, 0.05, fract(sqrt(max(0.0, p.y - 0.70)) * 18.0));
	float floor_tone = (0.033 + exp(-pow((p.x - 0.67) / 0.18, 2.0)) * (1.0 - p.y) * 0.67) * mix(0.62, 1.0, tile * mortar);
	intensity = mix(intensity, floor_tone, floor_zone);
	intensity *= mix(0.22, 1.0, smoothstep(0.26, 0.53, p.x));
	intensity *= 1.0 - smoothstep(0.88, 1.04, p.x) * 0.80;
	float grain = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453);
	intensity = clamp(intensity + (grain - 0.5) * (0.023 + intensity * 0.055), 0.0, 1.0);
	COLOR = vec4(vec3(intensity), 1.0);
}
