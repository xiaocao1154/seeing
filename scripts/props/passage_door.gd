extends Node3D
class_name PassageDoor

# 使用同一门扇移动外观和碰撞。手动门可原地收起，感应门沿轨道滑动。
signal opened

const SLIDE_SECONDS := 0.30
const SENSOR_HOLD_SECONDS := 0.75

var _leaf: StaticBody3D
var _closed_at: Vector3
var _travel: Vector3
var _sensor: Area3D
var _blocking_shapes: Array[CollisionShape3D] = []
var _fraction := 0.0
var _remaining_hold := 0.0
var _automatic := false

func setup(leaf: StaticBody3D, aperture: Vector3, automatic: bool, travel: Vector3 = Vector3.ZERO) -> void:
	_leaf = leaf
	_closed_at = leaf.position
	_automatic = automatic
	_travel = travel
	for node in leaf.get_children():
		if node is CollisionShape3D:
			_blocking_shapes.append(node as CollisionShape3D)
	_sensor = Area3D.new()
	_sensor.name = "DoorSensor"
	_sensor.collision_layer = 0
	_sensor.collision_mask = 1
	_sensor.monitoring = true
	_sensor.monitorable = false
	_sensor.position = to_local(leaf.global_position)
	var sensor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.35 if automatic else maxf(0.66, aperture.x), aperture.y, aperture.z)
	sensor_shape.shape = box
	_sensor.add_child(sensor_shape)
	add_child(_sensor)
	set_physics_process(automatic)

func is_open() -> bool:
	return _fraction >= 1.0

func open_manually() -> bool:
	if _automatic or is_open():
		return false
	_move_leaf(1.0)
	return true

func close_manually() -> bool:
	if _automatic or not is_open() or _nearby_person():
		return false
	_move_leaf(0.0)
	return true

func _physics_process(delta: float) -> void:
	if not _automatic:
		return
	# 有人在门口就保持开门。关门途中回到感应区，也会重新打开。
	if _nearby_person():
		_remaining_hold = SENSOR_HOLD_SECONDS
	else:
		_remaining_hold = maxf(0.0, _remaining_hold - delta)
	var target := 1.0 if _remaining_hold > 0.0 else 0.0
	var next := move_toward(_fraction, target, delta / SLIDE_SECONDS)
	if next != _fraction:
		_move_leaf(next)

func _nearby_person() -> bool:
	for body in _sensor.get_overlapping_bodies():
		if body is CharacterBody3D:
			return true
	return false

func _move_leaf(fraction: float) -> void:
	var was_open := is_open()
	_fraction = fraction
	_leaf.position = _closed_at + _travel * fraction
	_leaf.visible = _travel != Vector3.ZERO or not is_open()
	for collider in _blocking_shapes:
		collider.disabled = is_open()
	if not was_open and is_open():
		opened.emit()
