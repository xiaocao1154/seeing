extends Node
class_name RestSeat

const LEAVE_DISTANCE := 0.65
const MAX_NOISE := 0.52

var _level: LifeLevel
var _at := Vector3.ZERO
var _sitting := false

func setup(level: LifeLevel, marker: StaticBody3D) -> void:
	_level = level
	level.interaction(marker, Vector3.UP * 0.30, "休息 / 起身", _toggle)
	set_physics_process(false)

func _toggle() -> void:
	if _sitting:
		_stand_up("歇过了。可以继续走。")
		return
	var player := _level.perception.player
	if not is_instance_valid(player):
		return
	if _level.perception.noise > MAX_NOISE:
		_level.answer("这边太吵了，换个地方歇会儿。")
		return
	_at = player.global_position
	_sitting = true
	_level.condition.seated_rest = true
	_level.rest_exit = _toggle
	_level.condition.confirm(0.72)
	set_physics_process(true)
	_level.answer("摸到一张长椅。坐下来缓一缓，想走就起身。")

func _physics_process(_delta: float) -> void:
	var perception := _level.perception
	if not is_instance_valid(perception.player) or _level.completed:
		_stand_up("")
	elif perception.interruption > 0.0 or perception.noise > MAX_NOISE:
		_stand_up("周围有动静。先起身听一听。")
	elif perception.player.global_position.distance_to(_at) > LEAVE_DISTANCE or (
			Input.get_vector("move_left", "move_right", "move_up", "move_down").length() > 0.15):
		_stand_up("")

func _stand_up(note: String) -> void:
	_sitting = false
	_level.condition.seated_rest = false
	_level.rest_exit = Callable()
	set_physics_process(false)
	if not note.is_empty():
		_level.answer(note)

func _exit_tree() -> void:
	if is_instance_valid(_level) and _sitting:
		_level.condition.seated_rest = false
		_level.rest_exit = Callable()
