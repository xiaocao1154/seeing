extends Node3D
class_name ProbeTool

# 手持探测杆：世界空间节点挂在相机下，不是 2D 贴图。
# 暖白折叠杖、深色橡胶握把、反光带和滚动杖头。
# 敲击动画由 play_strike() 触发，与射线声波同帧（第二阶段声波订阅 TlaEvents）。

var _base_position: Vector3 = Vector3(0.34, -0.30, -0.62)
var _base_rotation: Vector3 = Vector3(2.0, 7.0, -13.0)
var _tip_mat: StandardMaterial3D
var _tip: MeshInstance3D
var _rod: Node3D
var _soft_tip := false
var _strike_motion: Tween
var _sweeping := false
const TIP_ENERGY: float = 2.4

# 熄灭态：几乎全黑，但仍留一点体积感，避免看起来像"探测杆断了"
const TIP_DARK: Color = Color(0.035, 0.045, 0.055, 1.0)

func _ready() -> void:
	position = _base_position
	rotation_degrees = _base_rotation
	_build()

func _paint(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	return mat

func _build() -> void:
	# 握把以手心为原点。扫探时只让杖身适配接触距离，不拉长手臂。
	_rod = Node3D.new()
	_rod.name = "FoldingCane"
	add_child(_rod)
	var rubber := _paint(Color("#241e20"))
	var band := _paint(Color("#a37339"))
	var grip := _paint(Color("#47403b"))
	var chalk := _paint(Color("#afa58e"))
	var tape := _paint(Color("#b74d36"))
	var skin := _paint(Color("#6a5141"))
	var shadow := _paint(Color("#47342c"))
	var sleeve := _paint(Color("#242738"))
	_segment(_rod, "Shaft", 0.0, -0.89, 0.011, 0.009, chalk)
	for joint in [-0.29, -0.57]:
		_segment(_rod, "Joint", joint, joint - 0.026, 0.013, 0.012, rubber)
		_segment(_rod, "Brass", joint, joint - 0.006, 0.0135, 0.0135, band)
	_segment(_rod, "Reflector", -0.71, -0.84, 0.0105, 0.0105, tape)
	_segment(_rod, "Socket", -0.86, -0.91, 0.012, 0.014, rubber)
	_segment(_rod, "Axle", -0.88, -0.90, 0.014, 0.014, band)
	_tip_mat = _paint(TlaConfig.visual.probe_tip_color)
	_tip_mat.emission_enabled = true
	_tip_mat.emission = TlaConfig.visual.sonar_color
	_tip_mat.emission_energy_multiplier = TIP_ENERGY
	_tip = _segment(_rod, "EmissiveTip", -0.91, -0.952, 0.019, 0.022, _tip_mat)
	_segment(self, "Grip", 0.12, -0.08, 0.022, 0.018, rubber)
	_segment(self, "GripRim", -0.075, -0.092, 0.021, 0.015, band)
	for i in 4:
		var z := -0.070 + i * 0.012
		_segment(self, "Rib", z, z + 0.006, 0.020, 0.020, grip)
	var arm := _segment(self, "Forearm", 0.50, 0.13, 0.074, 0.048, sleeve)
	arm.position += Vector3(0.048, -0.066, 0)
	arm.rotation_degrees += Vector3(17, 12, 0)
	_segment(self, "Cuff", 0.173, 0.115, 0.050, 0.046, grip)
	_segment(self, "Wrist", 0.124, 0.061, 0.038, 0.039, shadow)
	_round("Palm", Vector3(0.013, -0.008, 0.046), Vector3(0.036, 0.037, 0.063), skin)
	for i in 4:
		_round("Knuckle", Vector3(-0.012, -0.019, 0.001 + i * 0.024),
			Vector3(0.023, 0.023, 0.012), skin if i < 2 else shadow)
	_round("Thumb", Vector3(-0.012, 0.017, 0.022), Vector3(0.018, 0.017, 0.048), skin).rotation_degrees.x = -9

func _segment(parent: Node3D, tag: String, start: float, end: float, r0: float, r1: float, mat: Material) -> MeshInstance3D:
	var cylinder := CylinderMesh.new()
	cylinder.radial_segments = 10
	cylinder.rings = 0
	cylinder.height = absf(end - start)
	cylinder.bottom_radius = r0
	cylinder.top_radius = r1
	var part := MeshInstance3D.new()
	part.name = tag
	EdgeMeshFactory.apply_mesh(part, cylinder)
	part.rotation_degrees.x = -90
	part.position.z = (start + end) * 0.5
	part.material_override = mat
	parent.add_child(part)
	return part

func _round(tag: String, center: Vector3, radii: Vector3, mat: Material) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 10
	sphere.rings = 5
	var part := MeshInstance3D.new()
	part.name = tag
	EdgeMeshFactory.apply_mesh(part, sphere)
	part.scale = radii
	part.position = center
	part.material_override = mat
	add_child(part)
	return part

# 敲击动画。旧版只沿 +Z 平移 0.035m——那点位移在 1600p 下基本看不出来，
# 玩家的感受就是"按了没反应"。现在改成真正的"挥杆"：
#   1) 杆头向前下方砸（平移 -Z + 绕 X 下压），不是单纯往镜头方向缩
#   2) 发光端在触地瞬间放大 1.9 倍，给出一个明确的"点到了"的顿点
#   3) 重敲的行程和角度都明显大于轻敲——力度差异要看得见，不只听得见
# absorbed = 敲在吸音棉上：杆子沉下去、几乎不弹，发光端熄灭。
func use_grayscale() -> void:
	_soft_tip = true
	if _tip_mat != null:
		_tip_mat.albedo_color = _tip_color()
		_tip_mat.emission = Color("#968464")

func _tip_color() -> Color:
	return Color("#dfcfac") if _soft_tip else TlaConfig.visual.probe_tip_color

func pose_sweep(point: Vector3) -> void:
	if not _sweeping:
		_sweeping = true
		if _strike_motion != null and _strike_motion.is_valid():
			_strike_motion.kill()
		_tip.scale = Vector3.ONE
		_tip_mat.albedo_color = _tip_color()
		_tip_mat.emission_energy_multiplier = TIP_ENERGY
	position = _base_position
	var distance := global_position.distance_to(point)
	if distance > 0.03:
		look_at(point, Vector3.UP)
		_rod.scale.z = distance / absf(_tip.position.z)

func end_sweep() -> void:
	_sweeping = false
	position = _base_position
	rotation_degrees = _base_rotation
	_rod.scale.z = 1.0

func play_strike(is_heavy: bool, absorbed: bool = false) -> void:
	if _sweeping:
		end_sweep()
	if _strike_motion != null and _strike_motion.is_valid():
		_strike_motion.kill()
	# 连敲打断吸音动画时，先恢复杖头，避免下一敲仍处于熄灭状态。
	_tip_mat.albedo_color = _tip_color()
	_tip_mat.emission_energy_multiplier = TIP_ENERGY
	_tip.scale = Vector3.ONE
	if absorbed:
		# 发光端熄灭 0.55s 才恢复：这是玩家唯一能立刻看见的"没有回声"信号。
		# 注意材质是 UNSHADED，可见亮度来自 albedo_color 而不是 emission
		# （unshaded 下 emission 基本不参与输出），所以两个都要压。
		var dull := create_tween()
		_strike_motion = dull
		dull.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		dull.tween_property(self, "position", _base_position + Vector3(0.0, -0.03, 0.02), 0.07)
		dull.parallel().tween_property(self, "rotation_degrees",
			_base_rotation + Vector3(7.0, 0.0, -2.0), 0.07)
		if _tip != null:
			dull.parallel().tween_property(_tip, "scale", Vector3.ONE * 0.7, 0.07)
		if _tip_mat != null:
			dull.parallel().tween_property(_tip_mat, "albedo_color", TIP_DARK, 0.07)
			dull.parallel().tween_property(_tip_mat, "emission_energy_multiplier", 0.0, 0.07)
		dull.tween_property(self, "position", _base_position, 0.26)
		dull.parallel().tween_property(self, "rotation_degrees", _base_rotation, 0.26)
		if _tip != null:
			dull.parallel().tween_property(_tip, "scale", Vector3.ONE, 0.26)
		if _tip_mat != null:
			dull.tween_property(_tip_mat, "albedo_color", _tip_color(), 0.55)
			dull.parallel().tween_property(_tip_mat, "emission_energy_multiplier", TIP_ENERGY, 0.55)
		return

	var reach := 0.15 if is_heavy else 0.09      # 向前下方砸的行程（米）
	var dip := 20.0 if is_heavy else 12.0        # 杆头下压角度（度）
	var twist := 9.0 if is_heavy else 5.0        # 侧倾角度（度）
	var out_time := 0.055 if is_heavy else 0.04
	var back_time := 0.22 if is_heavy else 0.14
	var tip_pop := 2.2 if is_heavy else 1.7

	var t := create_tween()
	_strike_motion = t
	t.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "position", _base_position + Vector3(0.0, -0.02, -reach), out_time)
	t.parallel().tween_property(self, "rotation_degrees",
		_base_rotation + Vector3(-dip, 0.0, twist), out_time)
	if _tip != null:
		t.parallel().tween_property(_tip, "scale", Vector3.ONE * tip_pop, out_time)
	t.tween_property(self, "position", _base_position, back_time)
	t.parallel().tween_property(self, "rotation_degrees", _base_rotation, back_time)
	if _tip != null:
		t.parallel().tween_property(_tip, "scale", Vector3.ONE, back_time)
