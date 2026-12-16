extends Node3D

# 与右手盲杖相同的低模材质。左臂只提供动作反馈，没有探测射线或额外碰撞体。
var _lift := 0.0

func _ready() -> void:
	name = "ProtectiveArm"
	_add_part(Vector3(0.0, 0.14, 0.0), Vector3(0.076, 0.29, 0.08), 0.080)
	_add_part(Vector3(0.0, 0.274, 0.0), Vector3(0.080, 0.016, 0.081), 0.145)
	_add_part(Vector3(0.0, 0.334, 0.0), Vector3(0.055, 0.104, 0.086), 0.104)
	hide()

func _add_part(at: Vector3, size: Vector3, shade: float) -> void:
	var box := BoxMesh.new()
	box.size = size
	var part := MeshInstance3D.new()
	EdgeMeshFactory.apply_mesh(part, box)
	part.material_override = EdgeMeshFactory.line_material(Color(shade, shade, shade))
	part.position = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)

func pose(raised: bool, delta: float) -> void:
	_lift = move_toward(_lift, 1.0 if raised else 0.0, 6.0 * delta)
	visible = _lift > 0.0
	if visible:
		var blend := smoothstep(0.0, 1.0, _lift)
		position = Vector3(-0.32, lerpf(-0.65, -0.17, blend), -0.43)
		rotation.z = lerpf(-0.4, -1.32, blend)
