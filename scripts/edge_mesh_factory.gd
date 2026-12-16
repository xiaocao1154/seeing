extends RefCounted
class_name EdgeMeshFactory

# 纯线条几何工厂：只画 12 条棱，不用 wireframe 材质（避免三角剖分对角线）。
# 用 ArrayMesh 静态提交顶点，而不是 ImmediateMesh——headless/dummy 渲染器下 ImmediateMesh 会报空 mesh。

static func box_edges(size: Vector3) -> ArrayMesh:
	var h := size * 0.5
	var p: Array[Vector3] = [
		Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z),
		Vector3(h.x, -h.y, h.z), Vector3(-h.x, -h.y, h.z),
		Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z),
		Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z),
	]
	var edges: Array = [
		[0, 1], [1, 2], [2, 3], [3, 0],
		[4, 5], [5, 6], [6, 7], [7, 4],
		[0, 4], [1, 5], [2, 6], [3, 7],
	]
	var vertices := PackedVector3Array()
	for e in edges:
		vertices.append(p[int(e[0])])
		vertices.append(p[int(e[1])])
	return _to_line_mesh(vertices)

# 平面矩形描边（用于出口门洞暖金轮廓）
static func rect_edges(width: float, height: float) -> ArrayMesh:
	var hw := width * 0.5
	var hh := height * 0.5
	var p: Array[Vector3] = [
		Vector3(-hw, -hh, 0.0), Vector3(hw, -hh, 0.0),
		Vector3(hw, hh, 0.0), Vector3(-hw, hh, 0.0),
	]
	var vertices := PackedVector3Array()
	for i in range(4):
		vertices.append(p[i])
		vertices.append(p[(i + 1) % 4])
	return _to_line_mesh(vertices)

# 任意折线：出口符号、盲道条纹、电线都用它。
static func polyline(points: PackedVector3Array) -> ArrayMesh:
	var vertices := PackedVector3Array()
	for i in range(points.size() - 1):
		vertices.append(points[i])
		vertices.append(points[i + 1])
	return _to_line_mesh(vertices)

# 成对线段：每两个顶点一条独立线，彼此不连。
# 道具的轮辐、车架、砖缝、凸点都是这种数据；用 polyline 会把它们首尾串起来，
# 画面就变成一团交叉乱线——这不是风格，是 bug。
static func segments(points: PackedVector3Array) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var i := 0
	while i + 1 < points.size():
		vertices.append(points[i])
		vertices.append(points[i + 1])
		i += 2
	return _to_line_mesh(vertices)

# 圆环（XY 平面，法线 +Z）：车轮、井口、双环出口标识。
static func circle_edges(radius: float, segments: int = 20) -> ArrayMesh:
	var pts := PackedVector3Array()
	for i in range(segments + 1):
		var a := TAU * float(i) / float(segments)
		pts.append(Vector3(cos(a) * radius, sin(a) * radius, 0.0))
	return polyline(pts)

# 竖直圆环（XZ 平面，法线 +Y）：躺在地上的井口、地面符号。
static func circle_edges_flat(radius: float, segments: int = 20) -> ArrayMesh:
	var pts := PackedVector3Array()
	for i in range(segments + 1):
		var a := TAU * float(i) / float(segments)
		pts.append(Vector3(cos(a) * radius, 0.0, sin(a) * radius))
	return polyline(pts)

static func _to_line_mesh(vertices: PackedVector3Array) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	return mesh

# headless 的 dummy 渲染器在退出时若仍持有 Mesh 引用会报 “Parameter m is null”。
# 统一走这里挂载：退出树时先清空引用，真实渲染路径不受影响。
static func apply_mesh(mi: MeshInstance3D, mesh: Mesh) -> void:
	mi.mesh = mesh
	mi.tree_exiting.connect(_clear_mesh.bind(mi))

static func _clear_mesh(mi: MeshInstance3D) -> void:
	mi.mesh = null

static func line_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	return mat
