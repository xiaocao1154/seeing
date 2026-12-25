extends Node3D
class_name RevealTarget

# 声呐显影载体：波前扫到 → 线框抬亮 → hold → 淡出回黑暗。
# 未敲击时颜色几乎等于背景（wire_hidden），玩家不敲就看不见——这是盲杖存在的理由。
# requires_conduction：只有金属管导声才能照亮（墙后目标），普通圆波无效，用于 1-1 谜题。

@export var material_id: StringName = &"wood"
@export var bound_radius: float = 1.0
@export var peak_brightness_value: float = 0.5
@export var size: Vector3 = Vector3.ONE
@export var requires_conduction: bool = false
# 薄壁透声：普通波穿不过，只有重敲的脉冲能透过去显影。
# 这是"重敲"第二个独占能力（第一个是激发共鸣结构），也是 1-2 的谜题基础：
# 玩家先重敲薄壁，隐约看到墙后有门，才知道该往哪走。
@export var penetrable_by_heavy: bool = false

var edge_mesh: MeshInstance3D
var solid_mesh: MeshInstance3D
# 3D 文字（禁停牌等道具）：跟着显影一起亮，不敲之前牌子上的字也是黑的。
var label_3d: Label3D = null

var _dim: Color
var _lit: Color
var _hold: float = 1.4
var _fade: float = 1.0
var _trigger_time: float = -100.0
# 显影强度上限：重敲近场过曝时传 0.25，目标只能勉强描出一层轮廓。
# 这让"远波弱显影、近波强显影"成立，而不只是"扫到就一样亮"。
var _peak_intensity: float = 1.0
# 是否曾经被任何一次脉冲显影过。共鸣锁用它做前置条件：
# 没被导声照过之前，锁是"睡着的"，敲它不开门。
var ever_revealed: bool = false
var _legacy := true
var nearby_strength := 0.0

func _ready() -> void:
	add_to_group("reveal_targets")

func setup(p_edge: MeshInstance3D, p_solid: MeshInstance3D, p_material_id: StringName,
		p_bound: float, p_size: Vector3, p_requires_conduction: bool = false,
		p_penetrable_by_heavy: bool = false) -> void:
	edge_mesh = p_edge
	solid_mesh = p_solid
	material_id = p_material_id
	bound_radius = p_bound
	size = p_size
	requires_conduction = p_requires_conduction
	penetrable_by_heavy = p_penetrable_by_heavy
	var mat := TlaConfig.get_material(material_id)
	if mat != null:
		peak_brightness_value = mat.edge_brightness
	_dim = TlaConfig.visual.wire_hidden
	_lit = _material_light()
	_hold = TlaConfig.visual.reveal_hold
	_fade = TlaConfig.visual.ripple_fade_time
	_apply(0.0)

# 仅在有感知强度时上色。明暗、范围和消退时长仍由原系统决定。
func _material_light() -> Color:
	match material_id:
		&"metal": return Color("#ffecc4")
		&"wood": return Color("#edb473")
		&"water": return Color("#c5dad8")
		&"carpet": return Color("#d7a48a")
		_: return TlaConfig.visual.wire_lit

func trigger(intensity: float = 1.0) -> void:
	# 只有"实显影"才算数：重敲穿薄壁只给 0.38 的轮廓，
	# 那不是"看见了"，只是"感觉到那边有东西"，不能用来唤醒共鸣锁。
	if intensity >= 0.5:
		ever_revealed = true
	# 已经更亮的不被更弱的覆盖：同一目标被近波弱显影后，远波强显影仍能提亮。
	_peak_intensity = maxf(clampf(intensity, 0.0, 1.0), _current_intensity())
	_trigger_time = _now()
	_apply(_peak_intensity)

func use_street_palette(short_trace: bool = false) -> void:
	_legacy = false
	_dim = Color.BLACK
	_lit = _material_light()
	_hold = 0.10 if short_trace else (0.42 if TlaProgress.realism else 0.66)
	_fade = 0.28 if short_trace else (0.64 if TlaProgress.realism else 0.95)
	if solid_mesh != null and solid_mesh.material_override is ShaderMaterial:
		var mat := solid_mesh.material_override as ShaderMaterial
		mat.set_shader_parameter("u_wire_dim", Color.BLACK)
		mat.set_shader_parameter("u_wire_lit", _lit)
		mat.set_shader_parameter("u_clear_color", Color.BLACK)
		mat.set_shader_parameter("u_visibility", 0.0)
	_apply(0.0)

func _current_intensity() -> float:
	var t := _now() - _trigger_time
	if t < _hold:
		return _peak_intensity
	if t < _hold + _fade:
		return _peak_intensity * (1.0 - (t - _hold) / maxf(_fade, 0.01))
	return 0.0

func is_revealing() -> bool:
	return maxf(_current_intensity(), nearby_strength) > 0.005

func _process(_delta: float) -> void:
	var t := _now() - _trigger_time
	var intensity := 0.0
	if t < _hold:
		intensity = 1.0
	elif t < _hold + _fade:
		intensity = 1.0 - (t - _hold) / maxf(_fade, 0.01)
	_apply(maxf(intensity * _peak_intensity, nearby_strength))

func _apply(intensity: float) -> void:
	# 满亮段要把线框推到 wire_lit 本体，材质 edge_brightness 只用来拉开材质间梯度，
	# 不能再二次压暗（否则木/地毯显影后仍近黑，玩家看不出"敲到了东西"）。
	var lit := clampf(intensity, 0.0, 1.0) * (0.72 + 0.28 * clampf(peak_brightness_value, 0.0, 1.0))
	if edge_mesh != null:
		if not _legacy:
			edge_mesh.visible = lit > 0.005
		var edge_mat := edge_mesh.material_override as StandardMaterial3D
		if edge_mat != null:
			var col := _dim.lerp(_lit, lit)
			col.a = 1.0
			edge_mat.albedo_color = col
	if solid_mesh != null:
		var solid_mat: Material = solid_mesh.material_override
		if solid_mat is ShaderMaterial:
			(solid_mat as ShaderMaterial).set_shader_parameter("u_reveal", lit)
		elif solid_mat is StandardMaterial3D:
			var std := solid_mat as StandardMaterial3D
			var base := TlaConfig.visual.dark_surface_color if _legacy else Color.BLACK
			std.albedo_color = base.lerp(_lit, lit * 0.16)
	if label_3d != null and is_instance_valid(label_3d):
		label_3d.modulate = Color(_lit.r, _lit.g, _lit.b, lit)

# 波前到该结构表面的真实距离（盒体最近点，考虑旋转），避免大盒子提前亮。
func distance_from(world_point: Vector3) -> float:
	var local := to_local(world_point)
	var half := size * 0.5
	var closest := Vector3(
		clampf(local.x, -half.x, half.x),
		clampf(local.y, -half.y, half.y),
		clampf(local.z, -half.z, half.z)
	)
	return (local - closest).length()

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
