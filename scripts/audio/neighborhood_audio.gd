extends Node3D
class_name NeighborhoodAudio

# 区域音源按实际距离淡入淡出，与行人、车辆分组调音，复用同一套空间效果。
const AUDIO_ROOT := "res://assets/audio/"
const LoopPlayback := preload("res://scripts/audio/loop_playback.gd")
const SILENT_DB := -72.0
const MAX_OCCLUSION_DB := 9.0
const FADE_DB_PER_SECOND := 90.0
const RANGE_FADE_FRACTION := 0.32
const SPACE_FADE_SECONDS := 0.55
const OCCLUSION_INTERVAL := 0.16

var _street: StreetPerception
var _sources: Dictionary = {}
var _space: StringName = &""
var _space_elapsed := SPACE_FADE_SECONDS
var _mix_from := {}
var _occlusion_left := 0.0
var _playback_available := false
var _ending := false
var _crates: AudioStreamPlayer3D
var _knock_wait := 0.0
var _knock_index := 0
var _knock_count := 2

func setup(street: StreetPerception, zones: Array) -> void:
	_street = street
	_playback_available = DisplayServer.get_name() != "headless"
	AudioBus.build()
	TlaEvents.level_completed.connect(_fade_on_finish)
	var streams: Dictionary = {}
	for zone in zones:
		var id := StringName(zone.get("id", ""))
		var position_data: Array = zone.get("position", [])
		if id == &"" or _sources.has(id) or position_data.size() != 2:
			continue
		var path := String(zone.get("stream", ""))
		if not path.begins_with("res://"):
			path = AUDIO_ROOT + path
		if not streams.has(path):
			streams[path] = _load_loop(path)
		var stream := streams[path] as AudioStream
		if stream == null:
			push_warning("社区环境声缺少可循环资源：%s" % path)
			continue
		var player := AudioStreamPlayer3D.new()
		player.name = "NeighborhoodAudio_" + String(id).validate_node_name()
		player.stream = stream
		player.bus = AudioBus.BUS_ZONES
		if path.get_file() == "ambience.wav":
			player.set_meta("ambient_bed", true)
		elif path.get_file() == "market_murmur.wav":
			player.set_meta("orientation_hint", "附近几个人说话的声音")
		if zone.has("hint"):
			player.set_meta("orientation_hint", zone["hint"])
		player.max_distance = maxf(2.5, float(zone.get("range", 16.0)))
		player.unit_size = maxf(2.0, player.max_distance * 0.25)
		player.volume_db = SILENT_DB
		add_child(player)
		player.global_position = Vector3(
			float(position_data[0]), float(zone.get("height", 1.1)), float(position_data[1]))
		_sources[id] = {
			"player": player,
			"db": clampf(float(zone.get("db", -30.0)), -55.0, -10.0),
			"occluded": false,
			"range_sq": player.max_distance * player.max_distance,
			# 不同位置同一份录音错开起点，避免两边同时传来完全相同的一句话。
			"phase": (String(id).hash() % 997) / 997.0 * stream.get_length() * 0.98,
		}

func place_produce_crates(at: Vector3) -> void:
	if not _playback_available:
		return
	_crates = AudioStreamPlayer3D.new()
	_crates.name = "ProduceCrates"
	_crates.stream = preload("res://assets/audio/strike_wood_light_1.wav")
	_crates.bus = AudioBus.BUS_WORLD
	_crates.set_meta("orientation_hint", "菜摊上木筐碰了两下")
	_crates.max_distance = 16.0
	_crates.unit_size = 5.0
	_crates.max_db = -9.0
	add_child(_crates)
	_crates.global_position = at

func reserve_crates(reserved: bool) -> void:
	_knock_count = 3 if reserved else 2
	_knock_index = 0
	_knock_wait = 0.45
	if _crates != null:
		_crates.set_meta("orientation_hint", "菜摊的木筐响了三下" if reserved else "菜摊上木筐碰了两下")

# 摊主整理菜筐，声源固定在摊前。留出安静的间隔，便于听脚步和探杖。
func _tick_crates(inside: bool, ear: Vector3, elapsed: float) -> void:
	if _crates == null:
		return
	if not inside:
		if _crates.playing:
			_crates.stop()
		_knock_index = 0
		_knock_wait = 0.45
		return
	_knock_wait -= elapsed
	if _knock_wait > 0.0:
		return
	_knock_wait = 3.2 if _knock_index == _knock_count - 1 else 0.34
	if ear.distance_to(_crates.global_position) < _crates.max_distance:
		var clear := _street.can_reach(ear, _crates.global_position)
		_crates.volume_db = (-13.0 if _knock_index == 1 else -10.0) - (0.0 if clear else MAX_OCCLUSION_DB)
		_crates.attenuation_filter_cutoff_hz = 5000.0 if clear else 1500.0
		_crates.pitch_scale = 1.08 if _knock_index == 1 else 0.96
		_crates.play()
	_knock_index = (_knock_index + 1) % _knock_count

func update_listener(region: Dictionary, elapsed: float) -> void:
	if _ending or not is_instance_valid(_street) or not is_instance_valid(_street.player):
		return
	var space := StringName(region.get("id", ""))
	if not AudioSpace.PROFILES.has(space):
		space = StringName(region.get("space", "street"))
	if not AudioSpace.PROFILES.has(space):
		space = &"street"
	_update_space(space, elapsed)
	if not _playback_available:
		return
	var ear := _street.player.head_camera.global_position
	_tick_crates(region.get("id", "") == "market_hall", ear, elapsed)
	_occlusion_left -= elapsed
	var check_walls := _occlusion_left <= 0.0
	if check_walls:
		_occlusion_left = OCCLUSION_INTERVAL
	for id in _sources:
		_update_source(_sources[id], ear, elapsed, check_walls)

func get_source(id: StringName) -> AudioStreamPlayer3D:
	if not _sources.has(id):
		return null
	return _sources[id]["player"] as AudioStreamPlayer3D

func _update_source(source: Dictionary, ear: Vector3, elapsed: float, check_walls: bool) -> void:
	var player := source["player"] as AudioStreamPlayer3D
	var distance_sq := player.global_position.distance_squared_to(ear)
	if not player.playing and distance_sq >= source["range_sq"]:
		return
	var target_db := SILENT_DB
	if distance_sq < source["range_sq"]:
		var distance := sqrt(distance_sq)
		if check_walls or not player.playing:
			source["occluded"] = not _street.can_reach(ear, player.global_position)
		var fade_start := player.max_distance * (1.0 - RANGE_FADE_FRACTION)
		var edge := smoothstep(fade_start, player.max_distance, distance)
		var occlusion := MAX_OCCLUSION_DB if bool(source["occluded"]) else 0.0
		# 隔墙留下一点较闷的底声，不把整条道路突然静音。
		var cutoff := 1500.0 if bool(source["occluded"]) else 5000.0
		player.attenuation_filter_cutoff_hz = move_toward(
			player.attenuation_filter_cutoff_hz, cutoff, 18000.0 * elapsed)
		var duck := 3.0 if _street.focus and player.get_meta("ambient_bed", false) else 0.0
		target_db = lerpf(float(source["db"]) - occlusion - duck, SILENT_DB, edge)
	if not player.playing and target_db > SILENT_DB + 1.0:
		player.volume_db = SILENT_DB
		player.play(source["phase"])
	player.volume_db = move_toward(player.volume_db, target_db, FADE_DB_PER_SECOND * elapsed)
	if player.playing and player.volume_db <= SILENT_DB:
		player.stop()

func _load_loop(path: String) -> AudioStream:
	if not path.begins_with(AUDIO_ROOT) or path.begins_with(AUDIO_ROOT + "menu/"):
		return null
	return LoopPlayback.load_wave(path)

func _update_space(wanted: StringName, elapsed: float) -> void:
	if wanted != _space:
		var first_zone := _space == &""
		_space = wanted
		if first_zone:
			AudioBus.apply_space(wanted)
			return
		_mix_from = AudioBus.current_mix()
		_space_elapsed = 0.0
	if _space_elapsed >= SPACE_FADE_SECONDS:
		return
	_space_elapsed = minf(SPACE_FADE_SECONDS, _space_elapsed + elapsed)
	var t := smoothstep(0.0, SPACE_FADE_SECONDS, _space_elapsed)
	AudioBus.apply_space(_space, _mix_from, t)

func _fade_on_finish(_level_id: int, _style: StringName) -> void:
	if _ending:
		return
	_ending = true
	if _crates != null:
		_crates.stop()
	for source in _sources.values():
		var player := source["player"] as AudioStreamPlayer3D
		if player.playing:
			var fade := player.create_tween()
			fade.tween_property(player, "volume_db", SILENT_DB, 1.2)
			fade.tween_callback(player.stop)

func _exit_tree() -> void:
	if _space != &"" and _space == AudioBus.current_space() and _space_elapsed < SPACE_FADE_SECONDS:
		_update_space(_space, SPACE_FADE_SECONDS)
	for source in _sources.values():
		var player := source["player"] as AudioStreamPlayer3D
		if is_instance_valid(player):
			player.stop()
