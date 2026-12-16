shader_type canvas_item;
render_mode unshaded;

void fragment() {
	vec4 sample_color = texture(TEXTURE, UV);
	float gray = dot(sample_color.rgb, vec3(0.2126, 0.7152, 0.0722));
	float opacity = 1.0 - smoothstep(0.26, 0.84, gray);
	COLOR = vec4(vec3(gray * 0.46), opacity * sample_color.a);
}
