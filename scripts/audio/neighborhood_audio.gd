extends Node3D
class_name NeighborhoodAudio

# 区域音源按实际距离淡入淡出，集中复用原有世界音频总线和空间档案。
const AUDIO_ROOT := "res://assets/audio/"
const SILENT_DB := -72.0
const MAX_OCCLUSION_DB := 9.0
const FADE_DB_PER_SECOND := 90.0
const RANGE_FADE_FRACTION := 0.32
const SPACE_FADE_SECONDS := 0.55
const OCCLUSION_INTERVAL := 0.16

var _street: StreetPerception
var _sources: Dictionary = {}
var _reverb: AudioEffectReverb
var _tone: AudioEffectLowPassFilter
var _space_bus := -1
var _space: StringName = &""
var _space_elapsed := SPACE_FADE_SECONDS
var _mix_from: Array[float] = []
var _mix_to: Array[float] = []
var _occlusion_left := 0.0
var _playback_available := false

func setup(street: StreetPerception, zones: Array) -> void:
	_street = street
	_playback_available = DisplayServer.get_name() != "headless"
	AudioBus.build()
	_space_bus = AudioServer.get_bus_index(AudioBus.BUS_VERB)
	if _space_bus >= 0:
		_reverb = AudioServer.get_bus_effect(_space_bus, 0) as AudioEffectReverb
		_tone = AudioServer.get_bus_effect(_space_bus, 1) as AudioEffectLowPassFilter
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
		player.bus = AudioBus.BUS_WORLD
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
		}

func update_listener(region: Dictionary, elapsed: float) -> void:
	if not is_instance_valid(_street) or not is_instance_valid(_street.player):
		return
	var space := StringName(region.get("space", "street"))
	if not AudioSpace.PROFILES.has(space):
		space = &"street"
	_update_space(space, elapsed)
	if not _playback_available:
		return
	var ear := _street.player.head_camera.global_position
	_occlusion_left -= elapsed
	var check_walls := _occlusion_left <= 0.0
	if check_walls:
		_occlusion_left = OCCLUSION_INTERVAL
	for source in _sources.values():
		_update_source(source, ear, elapsed, check_walls)

func get_source(id: StringName) -> AudioStreamPlayer3D:
	if not _sources.has(id):
		return null
	return _sources[id]["player"] as AudioStreamPlayer3D

func _update_source(source: Dictionary, ear: Vector3, elapsed: float, check_walls: bool) -> void:
	var player := source["player"] as AudioStreamPlayer3D
	var distance := player.global_position.distance_to(ear)
	var target_db := SILENT_DB
	if distance < player.max_distance:
		if check_walls or not player.playing:
			source["occluded"] = not _street.can_reach(ear, player.global_position)
		var fade_start := player.max_distance * (1.0 - RANGE_FADE_FRACTION)
		var edge := smoothstep(fade_start, player.max_distance, distance)
		var occlusion := MAX_OCCLUSION_DB if bool(source["occluded"]) else 0.0
		target_db = lerpf(float(source["db"]) - occlusion, SILENT_DB, edge)
	if not player.playing and target_db > SILENT_DB + 1.0:
		player.volume_db = SILENT_DB
		player.play()
	player.volume_db = move_toward(player.volume_db, target_db, FADE_DB_PER_SECOND * elapsed)
	if player.playing and player.volume_db <= SILENT_DB:
		player.stop()

func _load_loop(path: String) -> AudioStream:
	if not path.begins_with(AUDIO_ROOT) or path.begins_with(AUDIO_ROOT + "menu/"):
		return null
	if not ResourceLoader.exists(path, "AudioStream"):
		return null
	var source := load(path) as AudioStreamWAV
	if source == null or source.get_length() <= 0.0:
		return null
	if source.loop_mode == AudioStreamWAV.LOOP_FORWARD and source.loop_end > source.loop_begin:
		return source
	var loop := source.duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_begin = 0
	loop.loop_end = roundi(loop.get_length() * loop.mix_rate)
	return loop

func _update_space(wanted: StringName, elapsed: float) -> void:
	if wanted != _space:
		var first_zone := _space == &""
		_space = wanted
		_mix_from = _capture_mix()
		if _street.audio != null:
			_street.audio.apply_space(wanted)
		else:
			AudioBus.apply_space(wanted)
		_mix_to = _capture_mix()
		_space_elapsed = SPACE_FADE_SECONDS if first_zone else 0.0
	if _space_elapsed >= SPACE_FADE_SECONDS or _mix_to.is_empty():
		return
	_space_elapsed = minf(SPACE_FADE_SECONDS, _space_elapsed + elapsed)
	var t := smoothstep(0.0, SPACE_FADE_SECONDS, _space_elapsed)
	_reverb.room_size = lerpf(_mix_from[0], _mix_to[0], t)
	_reverb.damping = lerpf(_mix_from[1], _mix_to[1], t)
	_reverb.wet = lerpf(_mix_from[2], _mix_to[2], t)
	_reverb.predelay_msec = lerpf(_mix_from[3], _mix_to[3], t)
	_tone.cutoff_hz = lerpf(_mix_from[4], _mix_to[4], t)
	AudioServer.set_bus_volume_db(_space_bus, lerpf(_mix_from[5], _mix_to[5], t))

func _capture_mix() -> Array[float]:
	if _reverb == null or _tone == null or _space_bus < 0:
		return []
	return [_reverb.room_size, _reverb.damping, _reverb.wet, _reverb.predelay_msec,
		_tone.cutoff_hz, AudioServer.get_bus_volume_db(_space_bus)]

func _exit_tree() -> void:
	if _space != &"" and _space == AudioBus.current_space() and _space_elapsed < SPACE_FADE_SECONDS:
		_update_space(_space, SPACE_FADE_SECONDS)
	for source in _sources.values():
		var player := source["player"] as AudioStreamPlayer3D
		if is_instance_valid(player):
			player.stop()
