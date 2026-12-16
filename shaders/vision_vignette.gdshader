// THE LAST AXIOM — vision_vignette.gdshader
// 低视力视角：周边视野衰减。
//
// 依据（不是凭空想的）：低视力/白内障的典型表现是对比敏感度下降、眩光敏感、
// 色觉变淡（"分不清深蓝和黑"）、以及像隔一层毛玻璃。视野缩小（管状视野）
// 是视网膜色素变性那一类的情况。
//
// 这里只做"周边衰减"这一层，而且是**软的**——不做成硬边黑筒。
// 硬筒在展台上看着很酷，玩两分钟就想摘掉。真实低视力的人也不是突然从能看见
// 掉进黑里，是渐渐模糊、对比度掉下去。
//
// 黑场抬升（"看不到纯黑"）由 vision_filter.gd 里的加法层负责，
// 因为那个需要 blend_add，和这里的 alpha 混合不能写在同一个 draw 里。

shader_type canvas_item;

uniform float u_strength = 0.42;                                  // 最大压暗程度
uniform float u_start = 0.72;                                     // 开始衰减的半径（单位：半屏高）
uniform float u_end = 1.50;                                       // 完全压暗的半径
uniform vec2 u_aspect = vec2(1.6, 1.0);                           // 屏幕宽高比，保证衰减是椭圆而非圆形
uniform vec4 u_edge_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);

void fragment() {
	vec2 p = (SCREEN_UV - 0.5) * u_aspect;
	float r = length(p) / 0.5;
	float v = smoothstep(u_start, u_end, r) * u_strength;
	COLOR = vec4(u_edge_color.rgb, clamp(v, 0.0, 1.0));
}
