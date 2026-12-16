extends CanvasLayer
class_name VisionFilter

# 低视力视角滤镜。两层，顺序有意义：
#
#   1) 黑场抬升（加法层）——真实空间里看不到纯黑。低视力尤其如此：
#      对比敏感度下降的直接表现就是"黑的地方也不是黑的，是一层脏雾"。
#      这一层把 #000 抬成深蓝灰，顺带压掉一点对比度。
#   2) 周边视野衰减（alpha 层）——越靠画面边缘越暗，中间保持清楚。
#
# 为什么不做成一整个后处理：gl_compatibility 下读 SCREEN_TEXTURE 要额外 backbuffer，
# 有兼容风险；而这两层用纯叠加就能出效果，稳定、零采样、几乎不吃性能。
#
# 放在 layer 0（HUD 是 1），所以滤镜不会压暗 HUD 文字——文字必须始终可读。

const VIGNETTE_SHADER: Shader = preload("res://shaders/vision_vignette.gdshader")

# 黑场抬升值（线性色）。0.004 约等于 sRGB #101318，只是一点脏雾。
# 第一版给到 0.010 + 0.9 的周边压暗，叠上声呐波列、碰撞点、回程波之后
# 整幅画面像蒙了三层滤镜——用户反馈"特效堆叠太多"。现在只留质感的下限。
@export var black_lift: Color = Color(0.004, 0.006, 0.010, 1.0)
@export var vignette_strength: float = 0.42
@export var vignette_start: float = 0.72
@export var vignette_end: float = 1.50

var _lift: ColorRect
var _vignette: ColorRect

func _ready() -> void:
	layer = 0
	_build_lift()
	_build_vignette()
	get_viewport().size_changed.connect(_on_viewport_resized)
	_on_viewport_resized()

func _build_lift() -> void:
	_lift = ColorRect.new()
	_lift.name = "BlackLift"
	_lift.color = black_lift
	_lift.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_lift.material = mat
	add_child(_lift)

func _build_vignette() -> void:
	_vignette = ColorRect.new()
	_vignette.name = "PeripheralFalloff"
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = VIGNETTE_SHADER
	mat.set_shader_parameter("u_strength", vignette_strength)
	mat.set_shader_parameter("u_start", vignette_start)
	mat.set_shader_parameter("u_end", vignette_end)
	_vignette.material = mat
	add_child(_vignette)

func _on_viewport_resized() -> void:
	var vp: Vector2 = get_viewport().size
	if vp.y <= 0.0:
		return
	for r in [_lift, _vignette]:
		var rect := r as ColorRect
		if rect == null:
			continue
		rect.position = Vector2.ZERO
		rect.size = vp
	# 用实际宽高比驱动椭圆衰减，否则 16:10 屏上左右会比上下先黑
	if _vignette != null:
		var mat := _vignette.material as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("u_aspect", Vector2(vp.x / vp.y, 1.0))
