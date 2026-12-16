extends Node3D
class_name ActiveTouch

const SWEEP_REACH := 1.37
const HAND_REACH := 0.86
const SWEEP_SPEED := 1.1
const MAX_ANGLE := 0.6
const SAFE_STEP := 0.13
const TACTILE_PAVING := &"tactile_paving"

var contact_body: CollisionObject3D
var contact_point := Vector3.INF
var cue_kind: StringName = &""
var _sweep_phase := 0.0
var _hand_side := 0
var _surface_id: StringName = &""
var _tactile_noted := false
var _next_note := 0.0
var _mark_left := 0.0
var _marker: MeshInstance3D

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var sphere := SphereMesh.new()
	sphere.radius = 0.027
	sphere.height = 0.054
	sphere.radial_segments = 8
	sphere.rings = 4
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.78, 0.78, 0.78)
	_marker = MeshInstance3D.new()
	_marker.mesh = sphere
	_marker.material_override = material
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marker.top_level = true
	add_child(_marker)
	_marker.hide()

func update_contact(player: FirstPersonPlayer, forward: Vector3, right: Vector3, delta: float,
		sweeping: bool, touching: bool) -> void:
	_next_note = maxf(0.0, _next_note - delta)
	_mark_left = maxf(0.0, _mark_left - delta)
	if _marker != null:
		_marker.visible = _mark_left > 0.0 and (touching or sweeping)
	if sweeping:
		_sweep(player, forward, delta)
		return
	if _sweep_phase > 0.0:
		_sweep_phase = 0.0
		_surface_id = &""
		_tactile_noted = false
		player.probe.end_sweep()
	if touching:
		_touch_edge(player, forward, right)
	else:
		_hand_side = 0
		_clear_contact()

func _sweep(player: FirstPersonPlayer, forward: Vector3, delta: float) -> void:
	_sweep_phase += delta
	_hand_side = 0
	var at := player.global_position
	var bearing := forward.rotated(Vector3.UP, sin(_sweep_phase * TAU * SWEEP_SPEED) * MAX_ANGLE)
	var tip := at + bearing * SWEEP_REACH + Vector3.UP * 0.12
	var obstacle := _cast(player, at + Vector3.UP * 0.29, tip)
	if not obstacle.is_empty():
		var nearer := Vector3(obstacle.position)
		player.probe.pose_sweep(nearer)
		_feedback(obstacle, &"obstacle", "杖尖碰到低处的障碍。")
		return
	var near_ground := _cast(player, at + Vector3.UP * 0.30, at - Vector3.UP * 0.22)
	var end_ground := _cast(player, tip + Vector3.UP * 0.18, tip - Vector3.UP * 0.54)
	if not end_ground.is_empty():
		tip = Vector3(end_ground.position)
	player.probe.pose_sweep(tip)
	if near_ground.is_empty():
		_clear_contact()
		return
	var floor_y := float(near_ground.position.y)
	if end_ground.is_empty() or tip.y < floor_y - SAFE_STEP:
		# 只标记已接触的近侧地面，不在不可达处补绘边缘。
		_feedback(near_ground, &"drop", "杖尖落空，前面可能有落差。")
		return
	if tip.y > floor_y + SAFE_STEP:
		_feedback(end_ground, &"rise", "杖尖摸到一处抬高的边缘。")
		return
	var collider := end_ground.collider as CollisionObject3D
	var tactile := _is_tactile_paving(collider, tip)
	var surface := TACTILE_PAVING if tactile else StringName(collider.get_meta("material_id", &""))
	if surface == _surface_id:
		_clear_contact()
		return
	var crossed_paving := _surface_id != &"" and (tactile or _surface_id == TACTILE_PAVING)
	_surface_id = surface
	if crossed_paving:
		_feedback(end_ground, &"tactile_edge", "杖尖扫过盲道边缘。", tactile and not _tactile_noted)
	elif tactile:
		_feedback(end_ground, TACTILE_PAVING, "杖尖摸到盲道的凸纹。", not _tactile_noted)
	else:
		var data := TlaConfig.get_material(surface)
		var line := "杖尖接触到地面。"
		if data != null and surface != &"":
			line = "杖尖摸到%s。" % data.display_name
		_feedback(end_ground, &"surface", line, true)
	_tactile_noted = _tactile_noted or tactile

func _is_tactile_paving(collider: CollisionObject3D, point: Vector3) -> bool:
	if collider.is_in_group("story_blind_path"):
		return true
	# 有的盲道和人行道共用地板。只判断杖尖确实敲到的地面位置。
	var contains_point: Callable = collider.get_meta("tactile_point_check", Callable())
	return contains_point.is_valid() and bool(contains_point.call(point))

func _touch_edge(player: FirstPersonPlayer, forward: Vector3, right: Vector3) -> void:
	var at := player.global_position
	var hit: Dictionary = {}
	var side := 0
	var low := false
	# 保持在同侧时先试原来那一侧。遇到转角再试斜前方。
	var ahead := Vector3.ZERO if _hand_side == 0 else forward * 0.22
	var candidates: Array[Vector3] = [right * _hand_side + ahead, forward, -right, right]
	for dir in candidates:
		if dir.is_zero_approx():
			continue
		var hand := at + Vector3.UP * 0.98
		var direction := dir.normalized()
		hit = _cast(player, hand, hand + direction * HAND_REACH)
		low = hit.is_empty()
		if low:
			hand = at + Vector3.UP * 0.35
			hit = _cast(player, hand, hand + direction * HAND_REACH)
		if not hit.is_empty():
			side = roundi(direction.dot(right))
			break
	if hit.is_empty():
		if cue_kind == &"edge" or cue_kind == &"low_edge":
			TlaEvents.tactile_feedback.emit("手离开了边缘。")
		_hand_side = 0
		_clear_contact()
		return
	var next_kind: StringName = &"low_edge" if low else &"edge"
	var line := "手摸到较低的边缘。" if low else "手摸到身边的边缘。"
	var corner := _hand_side != side and cue_kind in [&"edge", &"low_edge"]
	if corner:
		line = "手摸到一处转角。"
	_hand_side = side
	_feedback(hit, next_kind, line, corner and _next_note <= 0.0)
	if player.condition != null:
		player.condition.confirm(0.64)

func _cast(player: FirstPersonPlayer, origin: Vector3, end: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(origin, end, 1, [player.get_rid()])
	return player.get_world_3d().direct_space_state.intersect_ray(query)

func _clear_contact() -> void:
	contact_body = null
	contact_point = Vector3.INF
	cue_kind = &""

func _feedback(hit: Dictionary, kind: StringName, line: String, force_note := false) -> void:
	var changed := cue_kind != kind
	cue_kind = kind
	contact_body = hit.collider as CollisionObject3D
	contact_point = hit.position
	if _marker != null:
		_marker.global_position = contact_point + Vector3(hit.normal) * 0.028
	_mark_left = 0.13
	if force_note or (changed and _next_note <= 0.0):
		_next_note = 0.85
		TlaEvents.tactile_feedback.emit(line)
