extends Node3D
class_name StructureBuilder

# THE LAST AXIOM — 1-1「金属与吸音」白盒。
#
# 谜题链条（这是盲杖存在的理由）：
# 1) 世界默认不可见——不敲就什么都看不见。
# 2) 吸音棉墙挡住直路，敲它没有任何回波，看不见墙后。
# 3) 地上有一根金属管贯穿棉墙。敲管子，波头沿管轴跑到另一侧，
#    把墙后的「共鸣锁」与「出口门」显影出来（requires_conduction）。
# 4) 玩家绕右侧缺口走到墙后，敲共鸣锁 → 门开 → 走向出口。
#
# 材质梯度：金属 ×3 / 木 ×1 / 地毯 ×0.4 / 棉 ×0（完全无回波）。

var _gold_material: StandardMaterial3D

# 关卡通用尺寸。1-1 和 1-2 共用同一套，放在基类里避免两边各写一份。
const H := 3.2
const T := 0.2
const DOOR := 1.4

func build() -> void:
	var gold := TlaConfig.visual.exit_gold
	gold.a = TlaConfig.visual.exit_glow_intensity
	_gold_material = EdgeMeshFactory.line_material(gold)

	# --- 房间壳 ---
	_add_structure("Floor", Vector3(0.0, -0.12, 0.0), Vector3(26.0, 0.24, 44.0), &"wood")
	_add_structure("WallWest", Vector3(-9.0, 2.4, 0.0), Vector3(0.5, 4.8, 44.0), &"wood")
	_add_structure("WallEast", Vector3(9.0, 2.4, 0.0), Vector3(0.5, 4.8, 44.0), &"wood")
	_add_structure("WallFar", Vector3(0.0, 3.0, -21.0), Vector3(28.0, 6.0, 0.5), &"metal")
	_add_structure("WallBack", Vector3(0.0, 3.0, 21.0), Vector3(28.0, 6.0, 0.5), &"wood")

	# --- 近景参照物：保证任何一次轻敲都有可见反馈，不靠"恰好有高墙在半径内" ---
	_add_structure("PillarA", Vector3(-5.5, 2.2, 7.0), Vector3(0.55, 4.4, 0.55), &"metal")
	_add_structure("PillarB", Vector3(5.0, 2.2, 3.0), Vector3(0.55, 4.4, 0.55), &"metal")
	_add_structure("PillarC", Vector3(-6.0, 2.2, -8.0), Vector3(0.60, 4.4, 0.60), &"wood")
	_add_structure("LowBlock", Vector3(3.2, 0.35, 6.0), Vector3(1.6, 0.7, 1.6), &"carpet")
	_add_structure("LowSlab", Vector3(-3.0, 0.25, 10.0), Vector3(2.2, 0.5, 1.2), &"wood")

	# --- 吸音棉墙：挡住直路，右侧 x>3 留缺口可绕行 ---
	_add_structure("FoamWall", Vector3(-3.0, 1.6, -2.0), Vector3(12.0, 3.2, 0.4), &"foam")

	# --- 金属管：贯穿棉墙，两端分别落在墙前 / 墙后 ---
	var pipe := _add_structure("PipeMetal", Vector3(0.0, 0.35, -3.0),
		Vector3(0.18, 0.18, 10.0), &"metal")
	# conductor_ends 用本地坐标；声呐会按撞击点判断哪端近、往哪端跑。
	pipe.set_meta("conductor_ends", PackedVector3Array([
		Vector3(0.0, 0.0, 5.0), Vector3(0.0, 0.0, -5.0)
	]))

	# --- 墙后：出口门 + 共鸣锁（都只由金属管导声显影） ---
	var door := _add_structure("ExitDoor", Vector3(0.0, 1.6, -15.0),
		Vector3(3.0, 3.2, 0.25), &"metal", 0.0, true)
	_build_lock(Vector3(0.0, 1.1, -12.0), door)
	_build_exit_marker()

func _add_structure(obj_name: String, center: Vector3, size: Vector3, material_id: StringName,
		yaw: float = 0.0, requires_conduction: bool = false,
		penetrable_by_heavy: bool = false) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = obj_name
	add_child(body)
	body.position = center
	body.rotation.y = yaw
	body.set_meta("material_id", material_id)

	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)

	var solid := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	EdgeMeshFactory.apply_mesh(solid, box)
	var outline_mat := ShaderMaterial.new()
	outline_mat.shader = load("res://shaders/darkwire_outline.gdshader")
	outline_mat.set_shader_parameter("u_wire_dim", TlaConfig.visual.wire_dim)
	outline_mat.set_shader_parameter("u_wire_lit", TlaConfig.visual.wire_lit)
	outline_mat.set_shader_parameter("u_clear_color", TlaConfig.visual.clear_color)
	outline_mat.set_shader_parameter("u_outline_width", 0.55)
	outline_mat.set_shader_parameter("u_grid_scale", 0.0)
	outline_mat.set_shader_parameter("u_visibility", TlaConfig.visual.dark_visibility)
	outline_mat.set_shader_parameter("u_reveal", 0.0)
	solid.material_override = outline_mat
	body.add_child(solid)

	var edges := MeshInstance3D.new()
	EdgeMeshFactory.apply_mesh(edges, EdgeMeshFactory.box_edges(size))
	var edge_mat := EdgeMeshFactory.line_material(TlaConfig.visual.wire_hidden)
	edges.material_override = edge_mat
	body.add_child(edges)

	var reveal := RevealTarget.new()
	reveal.name = "RevealTarget"
	body.add_child(reveal)
	reveal.setup(edges, solid, material_id, size.length() * 0.5, size, requires_conduction,
		penetrable_by_heavy)
	return body

func _build_lock(pos: Vector3, door: Node3D) -> ResonanceLock:
	var lock := ResonanceLock.new()
	lock.name = "P1-LOCK"
	add_child(lock)
	lock.position = pos
	lock.door = door

	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.7, 0.7, 0.7)
	cs.shape = box
	lock.add_child(cs)

	var edges := MeshInstance3D.new()
	EdgeMeshFactory.apply_mesh(edges, EdgeMeshFactory.box_edges(Vector3(0.55, 0.55, 0.55)))
	var edge_mat := EdgeMeshFactory.line_material(TlaConfig.visual.wire_hidden)
	edges.material_override = edge_mat
	lock.add_child(edges)

	var solid := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.5, 0.5, 0.5)
	EdgeMeshFactory.apply_mesh(solid, bm)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = TlaConfig.visual.dark_surface_color
	solid.material_override = sm
	lock.add_child(solid)

	var reveal := RevealTarget.new()
	reveal.name = "RevealTarget"
	lock.add_child(reveal)
	reveal.setup(edges, solid, &"metal", 0.6, Vector3(0.7, 0.7, 0.7), true)
	return lock

func _build_exit_marker() -> void:
	# 出口金框放在门后，门开了才看得见它后面的空间。
	var frame := MeshInstance3D.new()
	frame.name = "ExitGoldOutline"
	EdgeMeshFactory.apply_mesh(frame, EdgeMeshFactory.rect_edges(2.6, 3.0))
	frame.material_override = _gold_material
	add_child(frame)
	frame.position = Vector3(0.0, 1.5, -16.2)

	var inner_mat := StandardMaterial3D.new()
	inner_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inner_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	inner_mat.albedo_color = Color(TlaConfig.visual.exit_gold.r, TlaConfig.visual.exit_gold.g,
		TlaConfig.visual.exit_gold.b, 0.16)
	var inner := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2.4, 2.8)
	EdgeMeshFactory.apply_mesh(inner, quad)
	inner.material_override = inner_mat
	add_child(inner)
	inner.position = Vector3(0.0, 1.5, -16.4)

# === 以下是关卡拼装用的通用房间零件，1-1 与 1-2 共用 ===
# 原先写在 Level11Builder 里，1-2 要用就得复制一份，所以上提到基类。

func _build_room_x(id: String, cx: float, w: float, d: float,
		open_w: bool, open_e: bool, floor_mat: StringName) -> void:
	_add_structure(id + "_floor", Vector3(cx, -0.12, 0.0), Vector3(w, 0.24, d), floor_mat)
	_add_structure(id + "_wall_n", Vector3(cx, H * 0.5, d * 0.5), Vector3(w + T, H, T), &"wood")
	_add_structure(id + "_wall_s", Vector3(cx, H * 0.5, -d * 0.5), Vector3(w + T, H, T), &"wood")
	_wall_with_door(id + "_wall_w", Vector3(cx - w * 0.5, H * 0.5, 0.0), d, open_w)
	_wall_with_door(id + "_wall_e", Vector3(cx + w * 0.5, H * 0.5, 0.0), d, open_e)

func _wall_with_door(wall_name: String, center: Vector3, length_z: float, has_door: bool) -> void:
	if not has_door:
		_add_structure(wall_name, center, Vector3(T, H, length_z + T), &"wood")
		return
	var seg := (length_z - DOOR) * 0.5
	var off := DOOR * 0.5 + seg * 0.5
	_add_structure(wall_name + "_a", center + Vector3(0.0, 0.0, off), Vector3(T, H, seg), &"wood")
	_add_structure(wall_name + "_b", center - Vector3(0.0, 0.0, off), Vector3(T, H, seg), &"wood")

func _build_corridor_x(id: String, x0: float, x1: float, width: float,
		floor_mat: StringName) -> void:
	var length := x1 - x0
	var cx := (x0 + x1) * 0.5
	_add_structure(id + "_floor", Vector3(cx, -0.12, 0.0), Vector3(length, 0.24, width), floor_mat)
	_add_structure(id + "_wall_n", Vector3(cx, H * 0.5, width * 0.5), Vector3(length, H, T), &"wood")
	_add_structure(id + "_wall_s", Vector3(cx, H * 0.5, -width * 0.5), Vector3(length, H, T), &"wood")

func _build_gold_frame(pos: Vector3, yaw_deg: float) -> void:
	var frame := MeshInstance3D.new()
	frame.name = "ExitGoldFrame"
	EdgeMeshFactory.apply_mesh(frame, EdgeMeshFactory.rect_edges(1.6, 2.8))
	var gold := TlaConfig.visual.exit_gold
	gold.a = TlaConfig.visual.exit_glow_intensity
	frame.material_override = EdgeMeshFactory.line_material(gold)
	add_child(frame)
	frame.position = pos
	frame.rotation_degrees.y = yaw_deg
