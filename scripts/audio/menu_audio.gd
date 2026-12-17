extends Node
class_name MenuAudio

# 主菜单的声音。
#
# 为什么必须做：这是一个关于"听"的游戏。玩家双击图标，看到的是一片黑底细线，
# 如果耳朵里也是完全的静音，第一反应不是"这是设计"，而是"音频坏了"。
# 菜单音乐随菜单节点销毁，进入关卡后只保留游戏本身的感知声音。
#   1) 菜单主题曲，缺少文件时沿用低音量的环境底声
#   2) 菜单项切换时的一声轻响（确认"你移动了"，而不是"页面重绘了"）
#   3) 确认时的一次盲杖点地——这是整个游戏的核心动词，开场就该出现一次

const AUDIO_DIR: String = "res://assets/audio/"
const AMB_DB: float = -34.0
const MENU_MUSIC := "res://assets/audio/menu/Stillness_at_the_Window.mp3"
const MENU_MUSIC_DB := -21.0

var _amb: AudioStreamPlayer
var _sfx: AudioStreamPlayer
var _tick_stream: AudioStreamWAV
var _confirm_stream: AudioStreamWAV
var _amb_tween: Tween
var _leaving := false

func _ready() -> void:
	AudioBus.build()
	# 菜单是"在楼里、还没出门"的状态，用楼道的空间
	AudioBus.apply_space(&"corridor")

	_tick_stream = _try_load("strike_plastic_light_0.wav")
	_confirm_stream = _try_load("strike_wood_light_0.wav")

	_sfx = AudioStreamPlayer.new()
	_sfx.name = "MenuSfx"
	_sfx.bus = AudioBus.BUS_SFX
	add_child(_sfx)

	_amb = AudioStreamPlayer.new()
	_amb.name = "MenuAmb"
	_amb.bus = AudioBus.BUS_MUSIC
	if ResourceLoader.exists(MENU_MUSIC, "AudioStreamMP3"):
		var music := load(MENU_MUSIC).duplicate() as AudioStreamMP3
		music.loop = true
		_amb.stream = music
	else:
		_amb.stream = _try_load("ambience.wav")
	_amb.volume_db = -60.0
	add_child(_amb)

	# headless（自动化验证）下不播：Dummy 音频驱动不推进 playback，
	# 循环流会挂在 AudioServer 上，退出时报 ObjectDB 泄漏。
	if DisplayServer.get_name() == "headless":
		return

	var t := Timer.new()
	t.wait_time = 0.4
	t.one_shot = true
	t.timeout.connect(_start_amb)
	add_child(t)
	t.start()

	# 开场一次点地：0.9 秒后，等底噪先铺好。
	# 这一下是全游戏第一次"敲"，它告诉玩家：这个世界是靠声音认的。
	var d := Timer.new()
	d.wait_time = 0.9
	d.one_shot = true
	d.timeout.connect(func() -> void: _play(_confirm_stream, -13.0, 0.92))
	add_child(d)
	d.start()

func _start_amb() -> void:
	if _leaving or _amb.stream == null:
		return
	_amb.play()
	if _amb_tween != null and _amb_tween.is_valid():
		_amb_tween.kill()
	_amb_tween = create_tween()
	var target_db := MENU_MUSIC_DB if _amb.stream is AudioStreamMP3 else AMB_DB
	_amb_tween.tween_property(_amb, "volume_db", target_db, 1.4)

func fade_out(duration: float) -> void:
	_leaving = true
	if _amb_tween != null and _amb_tween.is_valid():
		_amb_tween.kill()
	if duration <= 0.0 or not _amb.playing:
		_amb.stop()
		return
	_amb_tween = create_tween()
	_amb_tween.tween_property(_amb, "volume_db", -60.0, duration)
	_amb_tween.tween_callback(_amb.stop)

# 菜单项切换：极轻、极短。目的是"你动了"，不是"音效很好听"。
func tick() -> void:
	_play(_tick_stream, -26.0, randf_range(1.52, 1.68))

func confirm() -> void:
	_play(_confirm_stream, -11.0, randf_range(0.97, 1.03))

func _play(stream: AudioStreamWAV, db: float, pitch: float) -> void:
	if stream == null or _sfx == null or DisplayServer.get_name() == "headless":
		return
	_sfx.stream = stream
	_sfx.volume_db = db
	_sfx.pitch_scale = pitch
	_sfx.play()

func _try_load(name: String) -> AudioStreamWAV:
	var path := AUDIO_DIR + name
	if not ResourceLoader.exists(path):
		return null
	return load(path) as AudioStreamWAV

func _exit_tree() -> void:
	if _amb_tween != null:
		_amb_tween.kill()
		_amb_tween = null
	for p in [_amb, _sfx]:
		if p != null:
			if p.playing:
				p.stop()
			p.stream = null
