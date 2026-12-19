extends Node3D
class_name StreetPerception

const DISTRACTION_TIME := 1.15
const DISTRACTION_COOLDOWN := 4.0
const PASSIVE_RANGE := 9.0
const MAX_TRACES := 10
const COLLISION_SOUND := preload("res://assets/audio/impact_light.wav")
const FOCUS_BUS := &"World Focus"
const FOCUS_BOOST_DB := 4.0
const FOCUS_SCAN_SECONDS := 0.12
const FOCUS_MAX_RANGE := 18.0
const FOCUS_FORWARD_DOT := 0.76
const StreetHud := preload("res://scripts/hud/street_hud.gd")

var player: FirstPersonPlayer
var hud: SystemHUD
var audio: AudioDirector
var environment_at: Callable
var orientation_thought: Callable
var focus := false
var noise := 0.0
var interruption := 0.0
var _cooldown := 0.0
var _release_required := false
var _screen: StreetHud
var _initial := 6.0
var _thought_text := "还得去社区卫生服务中心。"
var _traces: Array[Node3D] = []
var _focused_sound: AudioStreamPlayer3D
var _focus_return_bus: StringName = AudioBus.BUS_WORLD
var _focus_scan_left := 0.0

func _ready() -> void:
	_screen = StreetHud.new()
	_screen.name = "StreetHUD"
	add_child(_screen)

func input_available() -> bool:
	return is_instance_valid(player) and player.is_physics_processing() \
		and not get_tree().paused and (hud == null or not hud.notes_open()) \
		and (TlaInput.touch_enabled() or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
			or DisplayServer.get_name() == "headless")

func _physics_process(delta: float) -> void:
	if not is_instance_valid(player):
		_release_focused_sound()
		return
	var p := player.global_position
	var noise_zone := 0.10 if p.x < 10.0 else (0.43 if p.x < 22.0 or p.x > 32.0 else 0.92)
	if environment_at.is_valid():
		var profile: Vector2 = environment_at.call(p)
		noise_zone = profile.x
		if player.condition != null:
			player.condition.familiarity = profile.y
	var severity := 1.0 if TlaProgress.realism else 0.6
	noise = move_toward(noise, noise_zone * severity, delta * 0.7)
	interruption = maxf(0.0, interruption - delta)
	_cooldown = maxf(0.0, _cooldown - delta)
	var held := Input.is_action_pressed("listen")
	if not held:
		_release_required = false
	focus = (held and not _release_required and interruption <= 0.0 and input_available()
		and not Input.is_action_pressed("trail") and not Input.is_action_pressed("sprint")
		and not Input.is_action_pressed("sweep"))
	player.listening = focus
	_update_sound_focus(delta)
	if player.condition != null:
		player.condition.focus = focus
		player.condition.noise = noise
	if audio != null and player.is_physics_processing():
		audio.set_ambient_offset(lerpf(-5.0, 8.0, noise) - (2.5 if focus else 0.0))
	_initial -= delta
	var orientation_text := String(orientation_thought.call()) if orientation_thought.is_valid() else ""
	var show_thought := (_initial <= 0.0 or not orientation_text.is_empty()) and interruption <= 0.0 and input_available()
	var covered := (hud != null and hud.notes_open()) or player.checklist_open()
	_screen.show_thought(_thought_text if orientation_text.is_empty() else orientation_text,
		show_thought, covered, delta)

func set_thought(text: String, show_at_start: bool = false) -> void:
	_thought_text = text
	if show_at_start:
		_initial = 0.0

func focused_sound_evidence() -> String:
	if not focus or not is_instance_valid(_focused_sound) or not _focused_sound.playing:
		return ""
	if _focused_sound.name == &"CrowdSteps":
		return "近处的脚步声"
	return String(_focused_sound.get_meta("orientation_hint", "一处声音"))

func set_prompt(text: String) -> void:
	_screen.set_prompt(text if input_available() else "")

func interrupt(at: Vector3) -> bool:
	if not input_available() or _cooldown > 0.0 or player.global_position.distance_to(at) > 7.0:
		return false
	interruption = DISTRACTION_TIME
	_cooldown = DISTRACTION_COOLDOWN
	_release_required = Input.is_action_pressed("listen")
	focus = false
	player.listening = false
	_release_focused_sound()
	if player.condition != null:
		player.condition.surprise()
	return true

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_release_focused_sound()
		if is_instance_valid(_screen):
			_screen.set_covered(true)

func _exit_tree() -> void:
	_release_focused_sound()

func _update_sound_focus(delta: float) -> void:
	if not focus:
		_release_focused_sound()
		return
	if AudioServer.is_bus_mute(0):
		_release_focused_sound()
		return
	var eye := player.head_camera.global_position
	if is_instance_valid(_focused_sound):
		# 保持关注的角度略宽于初次选中。小幅转头不抖动，转过身就能听另一处。
		if (_focused_sound.bus == FOCUS_BUS and _in_front(_focused_sound.global_position)
				and _audible_sound_db(_focused_sound, eye) > -INF
				and _can_hear_directly(_focused_sound, eye)):
			return
		_release_focused_sound()
	_focus_scan_left -= delta
	if _focus_scan_left > 0.0:
		return
	_focus_scan_left = FOCUS_SCAN_SECONDS
	var forward := -player.global_basis.z
	var best_score := -INF
	var candidate: AudioStreamPlayer3D
	for node in get_parent().find_children("*", "AudioStreamPlayer3D", true, false):
		var sound := node as AudioStreamPlayer3D
		if sound.bus != AudioBus.BUS_WORLD and sound.bus != AudioBus.BUS_ZONES:
			continue
		# 同一段空气底声在十多处铺设，不能当作十多个可识别的方向地标。
		if sound.get_meta("ambient_bed", false):
			continue
		var level_db := _audible_sound_db(sound, eye)
		if level_db == -INF:
			continue
		var bearing := sound.global_position - eye
		bearing.y = 0.0
		var alignment := forward.dot(bearing.normalized())
		var score := alignment * 7.0 + level_db * 0.12
		if alignment >= FOCUS_FORWARD_DOT and score > best_score and _can_hear_directly(sound, eye):
			best_score = score
			candidate = sound
	if candidate != null:
		_focus_return_bus = candidate.bus
		var index := AudioServer.get_bus_index(FOCUS_BUS)
		if index < 0:
			AudioBus.build()
			index = AudioServer.bus_count
			AudioServer.add_bus(index)
			AudioServer.set_bus_name(index, FOCUS_BUS)
			AudioServer.set_bus_volume_db(index, FOCUS_BOOST_DB)
		# 关注不能绕过玩家的分组音量或静音设置。
		AudioServer.set_bus_send(index, _focus_return_bus)
		candidate.bus = FOCUS_BUS
		_focused_sound = candidate

func _release_focused_sound() -> void:
	if is_instance_valid(_focused_sound) and _focused_sound.bus == FOCUS_BUS:
		_focused_sound.bus = _focus_return_bus
	_focused_sound = null
	_focus_scan_left = 0.0

func _audible_sound_db(sound: AudioStreamPlayer3D, eye: Vector3) -> float:
	if not sound.playing or sound.stream_paused or sound.is_queued_for_deletion() or sound.stream == null:
		return -INF
	var bus := AudioServer.get_bus_index(_focus_return_bus if sound.bus == FOCUS_BUS else sound.bus)
	if bus < 0 or AudioServer.is_bus_mute(bus):
		return -INF
	var reach := minf(sound.max_distance, FOCUS_MAX_RANGE) if sound.max_distance > 0.0 else FOCUS_MAX_RANGE
	if sound.global_position.distance_squared_to(eye) > reach * reach:
		return -INF
	var level_db := _estimated_sound_db(sound, eye)
	return level_db if level_db >= lerpf(-49.0, -37.0, noise) else -INF

func _estimated_sound_db(sound: AudioStreamPlayer3D, eye: Vector3) -> float:
	# 这里仅做选择门槛；衰减和左右定位仍由原 3D 声源处理。
	var ratio := maxf(1.0, sound.global_position.distance_to(eye) / maxf(0.1, sound.unit_size))
	match sound.attenuation_model:
		AudioStreamPlayer3D.ATTENUATION_DISABLED:
			return sound.volume_db
		AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE:
			return sound.volume_db - linear_to_db(ratio * ratio)
		AudioStreamPlayer3D.ATTENUATION_LOGARITHMIC:
			return sound.volume_db - log(ratio) * 10.0
		_:
			return sound.volume_db - linear_to_db(ratio)

func _can_hear_directly(sound: AudioStreamPlayer3D, eye: Vector3) -> bool:
	# 脚步声发在脚底，稍抬高取样点可避开地面本身。
	return can_reach(eye, sound.global_position + Vector3.UP * 0.08)

func play_collision(at: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var sound := AudioStreamPlayer3D.new()
	sound.stream = COLLISION_SOUND
	sound.bus = AudioBus.BUS_WORLD
	sound.unit_size = 3.0
	sound.volume_db = -16.0
	sound.max_distance = 13.0
	add_child(sound)
	sound.global_position = at
	sound.finished.connect(sound.queue_free)
	sound.play()

func can_reach(from: Vector3, to: Vector3, target: CollisionObject3D = null) -> bool:
	if not is_instance_valid(player):
		return false
	var query := PhysicsRayQueryParameters3D.create(from, to, 1, [player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit.get("collider") == target

func _in_front(at: Vector3) -> bool:
	var offset := at - player.global_position
	offset.y = 0.0
	return offset.length_squared() < 0.01 or (-player.global_basis.z).dot(offset.normalized()) > 0.62

func step_at(at: Vector3) -> void:
	if not input_available() or player.global_position.distance_to(at) > PASSIVE_RANGE:
		return
	var gain := _step_gain(at, true)
	if gain <= -10.0 or not can_reach(player.head_camera.global_position, at + Vector3.UP * 0.08):
		return
	_trace(at, clampf(0.32 + gain * 0.025, 0.08, 0.40), 0.60, 0.13)

func tactile_at(at: Vector3) -> void:
	_trace(at, 0.21, 0.52, 0.09)

func step_gain_db(at: Vector3) -> float:
	if not is_instance_valid(player):
		return 0.0
	# 只在迈步时取样。隔墙听见一点脚步，但不能像站在面前一样听清。
	var direct := can_reach(player.head_camera.global_position, at + Vector3.UP * 0.08)
	return _step_gain(at, direct)

func _step_gain(at: Vector3, direct: bool) -> float:
	var facing_bonus := 5.0 if direct and focus and _in_front(at) else 0.0
	var distraction := 4.5 if interruption > 0.0 else 0.0
	if player.condition != null:
		distraction += player.condition.fatigue * 3.0 + player.condition.tension * 4.0
	return -noise * 10.0 + facing_bonus - distraction - (0.0 if direct else 8.0)

func echo_strength() -> float:
	var quality := player.condition.reliability() if player != null and player.condition != null else 1.0
	return (1.0 - noise * 0.30 - (0.13 if interruption > 0.0 else 0.0)) * quality

func _trace(at: Vector3, alpha: float, lifetime: float, radius: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	while _traces.size() >= MAX_TRACES:
		_traces.pop_front().queue_free()
	var mesh := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = radius * 0.75
	ring.outer_radius = radius
	ring.rings = 12
	ring.ring_segments = 5
	EdgeMeshFactory.apply_mesh(mesh, ring)
	var mat := EdgeMeshFactory.line_material(Color(0.83, 0.83, 0.83, alpha))
	mesh.material_override = mat
	add_child(mesh)
	mesh.global_position = at
	_traces.append(mesh)
	var tween := mesh.create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, lifetime)
	tween.tween_callback(func() -> void:
		_traces.erase(mesh)
		mesh.queue_free()
	)
