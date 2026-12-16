extends Node3D
class_name ProbeTool

# 手持探测杆：世界空间节点挂在相机下，不是 2D 贴图。
# 深色金属主体 + 冷白发光端 + 少量机械结构，从屏幕右下方入画。
# 敲击动画由 play_strike() 触发，与射线声波同帧（第二阶段声波订阅 TlaEvents）。

var _base_position: Vector3 = Vector3(0.34, -0.30, -0.62)
var _base_rotation: Vector3 = Vector3(7.0, -13.0, -20.0)
var _tip_mat: StandardMaterial3D
var _tip: MeshInstance3D
var _monochrome := false
var _strike_motion: Tween
var _sweeping := false
const TIP_ENERGY: float = 2.4
# 熄灭态：几乎全黑，但仍留一点体积感，避免看起来像"探测杆断了"
const TIP_DARK: Color = Color(0.035, 0.045, 0.055, 1.0)

func _ready() -> void:
	position = _base_position
	rotation_degrees = _base_rotation
	_build()

func _build() -> void:
	var metal := StandardMaterial3D.new()
	metal.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# 线性值 0.02 → sRGB 约 0.16，暗但仍能读出金属体积，不抢发光端的注意力。
	metal.albedo_color = Color(0.020, 0.024, 0.028, 1.0)

	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color(0.055, 0.068, 0.078, 1.0)

	var tip_mat := StandardMaterial3D.new()
	tip_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tip_mat.albedo_color = TlaConfig.visual.probe_tip_color
	tip_mat.emission_enabled = true
	tip_mat.emission = TlaConfig.visual.sonar_color
	tip_mat.emission_energy_multiplier = TIP_ENERGY
	_tip_mat = tip_mat

	# 主杆，沿 -Z 指向准星。细长是"探测杆"的辨识关键——粗了会像刀或扳手。
	_add_box("Shaft", Vector3(0.0, 0.0, -0.30), Vector3(0.020, 0.020, 0.62), metal)
	# 握把与两道机械环
	_add_box("Grip", Vector3(0.0, 0.0, 0.03), Vector3(0.034, 0.034, 0.14), ring_mat)
	_add_box("CollarA", Vector3(0.0, 0.0, -0.17), Vector3(0.036, 0.036, 0.018), ring_mat)
	_add_box("CollarB", Vector3(0.0, 0.0, -0.47), Vector3(0.030, 0.030, 0.016), ring_mat)
	# 侧挂结构（少量机械感，不喧宾夺主）
	_add_box("SideBracket", Vector3(0.026, 0.016, -0.11), Vector3(0.012, 0.030, 0.10), ring_mat)

	# --- 小臂与手 ---
	# 之前只有一根杆，画面右下角孤零零一截，玩家没有"这是我的手"的感觉，
	# 于是整个人的存在感只剩一个针尖，任何牌子、任何车都显得比他大。
	# 补上小臂和握拳之后，杆子才连到身体上，"我在这个世界里有多高"才有参照。
	var arm_mat := StandardMaterial3D.new()
	arm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# 比杆子稍亮一档：手臂离眼睛更近，暗到看不见就白做了
	arm_mat.albedo_color = Color(0.052, 0.060, 0.068, 1.0)

	_add_box("Forearm", Vector3(0.008, -0.020, 0.30), Vector3(0.082, 0.082, 0.44), arm_mat)
	_add_box("Fist", Vector3(0.0, -0.004, 0.075), Vector3(0.062, 0.070, 0.13), arm_mat)
	# 手腕上一道细环，让"手—腕—杆"三段能分开读
	_add_box("WristRing", Vector3(0.0, 0.0, 0.145), Vector3(0.048, 0.052, 0.012), ring_mat)

	var tip := MeshInstance3D.new()
	tip.name = "EmissiveTip"
	var sphere := SphereMesh.new()
	sphere.radius = 0.020
	sphere.height = 0.040
	EdgeMeshFactory.apply_mesh(tip, sphere)
	tip.position = Vector3(0.0, 0.0, -0.62)
	tip.material_override = tip_mat
	add_child(tip)
	_tip = tip

func _add_box(obj_name: String, pos: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = obj_name
	var box := BoxMesh.new()
	box.size = size
	EdgeMeshFactory.apply_mesh(mi, box)
	mi.material_override = mat
	add_child(mi)
	mi.position = pos

# 敲击动画。旧版只沿 +Z 平移 0.035m——那点位移在 1600p 下基本看不出来，
# 玩家的感受就是"按了没反应"。现在改成真正的"挥杆"：
#   1) 杆头向前下方砸（平移 -Z + 绕 X 下压），不是单纯往镜头方向缩
#   2) 发光端在触地瞬间放大 1.9 倍，给出一个明确的"点到了"的顿点
#   3) 重敲的行程和角度都明显大于轻敲——力度差异要看得见，不只听得见
# absorbed = 敲在吸音棉上：杆子沉下去、几乎不弹，发光端熄灭。
func use_grayscale() -> void:
	_monochrome = true
	if _tip_mat != null:
		_tip_mat.albedo_color = _tip_color()
		_tip_mat.emission = Color(0.58, 0.58, 0.58)

func _tip_color() -> Color:
	return Color(0.81, 0.81, 0.81) if _monochrome else TlaConfig.visual.probe_tip_color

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
		scale.z = distance / absf(_tip.position.z)

func end_sweep() -> void:
	_sweeping = false
	position = _base_position
	rotation_degrees = _base_rotation
	scale.z = 1.0

func play_strike(is_heavy: bool, absorbed: bool = false) -> void:
	if _sweeping:
		end_sweep()
	if _strike_motion != null and _strike_motion.is_valid():
		_strike_motion.kill()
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
