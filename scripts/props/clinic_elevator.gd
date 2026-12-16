extends Node
class_name ClinicElevator

const FLOOR_HEIGHT := 3.25
const SHAFT_X := 67.25
const SHAFT_Z := 5.73
const Door := preload("res://scripts/props/passage_door.gd")
const STATE_IDLE := -1

var _level: LifeLevel
var _doors: Array[Node3D] = []
var _floor := 0
var _target := STATE_IDLE
var _wait := 0.0
var _rider: FirstPersonPlayer

func setup(level: LifeLevel) -> void:
	_level = level
	for floor in range(2):
		_build_landing(floor)
	set_physics_process(false)

func _build_landing(floor: int) -> void:
	var y := float(floor) * FLOOR_HEIGHT
	var suffix := str(floor + 1) + "楼"
	_level._add_structure("电梯厅地面" + suffix, Vector3(68.0, y - 0.08, SHAFT_Z),
		Vector3(5.25, 0.16, 2.75), &"concrete")
	for z in [4.43, 7.04]:
		_level._add_structure("电梯厅侧墙" + suffix, Vector3(68.0, y + 1.26, z),
			Vector3(5.25, 2.52, 0.16), &"concrete")
	_level._add_structure("电梯轿厢后墙" + suffix, Vector3(70.58, y + 1.26, SHAFT_Z),
		Vector3(0.16, 2.52, 2.75), &"metal")
	if floor == 1:
		_level._add_structure("二楼候梯厅护墙", Vector3(65.40, y + 1.26, SHAFT_Z),
			Vector3(0.16, 2.52, 2.75), &"concrete")
	for side in [-1.0, 1.0]:
		_level._add_structure("电梯门边框" + suffix, Vector3(SHAFT_X, y + 1.22, SHAFT_Z + side * 1.02),
			Vector3(0.22, 2.44, 0.62), &"metal")
	var panel := _level._add_structure("电梯门" + suffix, Vector3(SHAFT_X, y + 1.12, SHAFT_Z),
		Vector3(0.16, 2.24, 1.45), &"metal")
	var door := Door.new()
	add_child(door)
	door.setup(panel, Vector3(0.70, 2.3, 1.48), false, Vector3(0, 0, 1.48))
	_doors.append(door)
	_level.sign_at("电梯召唤牌" + suffix, Vector3(SHAFT_X - 0.32, y + 1.15, 6.48),
		"读取楼层 / 呼叫电梯", _call_at.bind(floor))
	_level.sign_at("轿厢楼层按钮" + suffix, Vector3(68.8, y + 1.16, 6.66),
		"选择到另一层", _choose_other_floor.bind(floor))
	_level._add_structure("候梯扶手" + suffix, Vector3(66.17, y + 0.64, 4.60),
		Vector3(1.32, 0.10, 0.12), &"metal")
	if floor == 1:
		_level.sign_at("二楼健康宣教厅路牌", Vector3(65.55, y + 1.25, 5.5),
			"摸读二楼门牌", func() -> void: _level.answer("二楼是健康宣教厅。预约报到在一楼。"))

func _call_at(floor: int) -> void:
	if _target != STATE_IDLE:
		_level.answer("电梯正在运行，请稍等。")
		return
	if floor == _floor:
		_doors[floor].open_manually()
		_level.answer("%d 楼。电梯门开了。进轿厢后可摸楼层按钮。" % (floor + 1))
		return
	if _close_current():
		_start_travel(floor)
		_level.answer("已呼叫电梯。先在门外等开门。")

func _choose_other_floor(floor: int) -> void:
	var player := _level.perception.player
	if _target != STATE_IDLE or floor != _floor or not _in_cabin(player, floor):
		_level.answer("请先进轿厢，再按楼层按钮。")
		return
	if not _close_current():
		return
	_rider = player
	_start_travel(1 - floor)
	_level.answer("已选 %d 楼。门关上后，电梯开始移动。" % (_target + 1))

func _close_current() -> bool:
	var door := _doors[_floor]
	if door.is_open() and not door.close_manually():
		_level.answer("门口还有人，请先离开门缝。")
		return false
	return true

func _start_travel(destination: int) -> void:
	_target = destination
	_wait = 1.7
	set_physics_process(true)

func _physics_process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	if _in_cabin(_rider, _floor):
		_rider.global_position.y += float(_target - _floor) * FLOOR_HEIGHT
		_rider.velocity = Vector3.ZERO
	_rider = null
	_floor = _target
	_target = STATE_IDLE
	_doors[_floor].open_manually()
	set_physics_process(false)
	_level.answer("%d 楼到了。电梯门已打开。" % (_floor + 1))

func _in_cabin(player: FirstPersonPlayer, floor: int) -> bool:
	if not is_instance_valid(player):
		return false
	var p := player.global_position
	return p.x > SHAFT_X + 0.40 and p.x < 70.43 and absf(p.z - SHAFT_Z) < 1.18 \
		and absf(p.y - float(floor) * FLOOR_HEIGHT) < 0.48
