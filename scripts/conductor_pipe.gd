extends StaticBody3D
class_name ConductorPipe

# 金属导声管：敲近端 → 青蓝波头沿管轴跑向远端 → 抵达时触发远端显影。
# 关键：波头是独立移动的物体，不依赖空气传播，所以穿吸音棉墙时连续、不断、不停。

@export var start_local: Vector3 = Vector3(-3.0, 0.0, 0.0)
@export var end_local: Vector3 = Vector3(4.0, 0.0, 0.0)
@export var travel_speed: float = 10.0
# 敲击判定半径：必须覆盖管长中段，否则玩家敲管子中央时波头起不来（旧值 1.4 只认两端）。
@export var hit_radius: float = 5.0
@export var material_id: StringName = &"metal"

var _length: float = 1.0
var _head: MeshInstance3D
var _trail: MeshInstance3D
var _head_mat: StandardMaterial3D
var _trail_mat: StandardMaterial3D
var _active: bool = false
var _travel: float = 0.0
var _from: Vector3
var _to: Vector3
var _dir: Vector3

func _ready() -> void:
	add_to_group("conductors")
	set_meta("material_id", material_id)
	set_meta("is_conductor", true)
	_build()
	_hide_energy()

func _build() -> void:
	var axis := end_local - start_local
	_length = maxf(axis.length(), 0.01)
	var mid := (start_local + end_local) * 0.5

	# 碰撞体做粗：声呐靠准星射线判定，管身太细（旧 0.18）玩家几乎瞄不中，导声谜题就卡死。
	# 0.55 的判定盒给"瞄准一段管子"留合理容错，视觉管身仍保持细。
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(_length, 0.55, 0.55)
	cs.shape = shape
	cs.position = mid
	add_child(cs)

	var sol_mat := StandardMaterial3D.new()
	sol_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sol_mat.albedo_color = TlaConfig.visual.dark_surface_color
	var solid := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(_length, 0.12, 0.12)
	EdgeMeshFactory.apply_mesh(solid, box)
	solid.material_override = sol_mat
	solid.position = mid
	add_child(solid)

	var edge := MeshInstance3D.new()
	EdgeMeshFactory.apply_mesh(edge, EdgeMeshFactory.box_edges(Vector3(_length, 0.12, 0.12)))
	# 与所有结构一致：未敲击时几乎等于背景色，敲击后才显影——盲杖是唯一感知手段。
	edge.material_override = EdgeMeshFactory.line_material(TlaConfig.visual.wire_hidden)
	edge.position = mid
	add_child(edge)

	# 管子本体也挂显影载体，敲它时线框抬亮，玩家能看清"有一根贯穿的管子"。
	# 载体放在 mid，使 RevealTarget 的盒体距离判定与管身对齐。
	var carrier := Node3D.new()
	carrier.name = "PipeCarrier"
	carrier.position = mid
	add_child(carrier)
	var reveal := RevealTarget.new()
	reveal.name = "RevealTarget"
	carrier.add_child(reveal)
	reveal.setup(edge, solid, material_id, _length * 0.5, Vector3(_length, 0.12, 0.12), false)

	_head_mat = _energy_material(1.0)
	_trail_mat = _energy_material(0.35)
	_head = MeshInstance3D.new()
	var head_box := BoxMesh.new()
	head_box.size = Vector3(0.5, 0.10, 0.10)
	EdgeMeshFactory.apply_mesh(_head, head_box)
	_head.material_override = _head_mat
	add_child(_head)

	_trail = MeshInstance3D.new()
	var trail_box := BoxMesh.new()
	trail_box.size = Vector3(1.5, 0.05, 0.05)
	EdgeMeshFactory.apply_mesh(_trail, trail_box)
	_trail.material_override = _trail_mat
	add_child(_trail)

func _energy_material(alpha: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(
		TlaConfig.visual.sonar_color.r,
		TlaConfig.visual.sonar_color.g,
		TlaConfig.visual.sonar_color.b,
		alpha
	)
	return mat

func _hide_energy() -> void:
	_head.visible = false
	_trail.visible = false

func world_start() -> Vector3:
	return to_global(start_local)

func world_end() -> Vector3:
	return to_global(end_local)

func trigger_conduction(hit_point: Vector3) -> bool:
	if _active:
		return false
	var near_start := hit_point.distance_to(world_start()) <= hit_point.distance_to(world_end())
	if near_start:
		_from = world_start()
		_to = world_end()
	else:
		_from = world_end()
		_to = world_start()
	var d := hit_point.distance_to(_from)
	if d > hit_radius and hit_point.distance_to(_to) > hit_radius:
		return false
	_dir = (_to - _from).normalized()
	_travel = 0.0
	_active = true
	print("[PIPE] wavehead start: %s -> %s" % [_from, _to])
	_head.visible = true
	_trail.visible = true
	return true

func _process(delta: float) -> void:
	if not _active:
		return
	_travel += travel_speed * delta
	var t := clampf(_travel / _length, 0.0, 1.0)
	var pos := _from.lerp(_to, t)
	_head.position = to_local(pos)
	var trail_t := clampf((_travel - 0.75) / _length, 0.0, 1.0)
	_trail.position = to_local(_from.lerp(_to, trail_t))
	if t >= 1.0:
		_active = false
		_hide_energy()
		print("[PIPE] wavehead arrived: %s" % _to)
		TlaEvents.conduction_finished.emit(_to)
