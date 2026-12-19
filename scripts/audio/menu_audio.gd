extends Node
class_name MenuAudio

# 菜单独占播放器，进入关卡后整个节点释放。旧曲仅本地提供。
const AUDIO_DIR := "res://assets/audio/"
const PIANO := AUDIO_DIR + "menu/Meditation_Impromptu_01.mp3"
const ORIGINAL := AUDIO_DIR + "menu/Stillness_at_the_Window.mp3"
# 两份源文件的综合响度为 -23.3 / -11.7 LUFS，默认听感取较轻的约 -40 LUFS。
const TRACKS := [
	{"path":PIANO, "title":"冥想即兴曲", "name":"Meditation Impromptu 01", "author":"Kevin MacLeod", "gain":-16.7},
	{"path":ORIGINAL, "title":"窗边的静谧", "name":"Stillness at the Window", "author":"原菜单音乐", "gain":-28.3},
]
var track := 0
var _switching := false
var _amb: AudioStreamPlayer
var _sfx: AudioStreamPlayer
var _tick_stream: AudioStreamWAV
var _confirm_stream: AudioStreamWAV
var _back_stream: AudioStreamWAV
var _cat_stream: AudioStreamWAV
var _shop_stream: AudioStreamWAV
var _last_sound := -1000
var _sound_frame := -1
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
	_sfx.bus = &"Master" # 菜单音效与关卡脚步音量分开，仍服从总音量。
	add_child(_sfx)

	_back_stream = _try_load("touch_read.wav")
	_cat_stream = _try_load("chime.wav")
	_shop_stream = _try_load("latch.wav")
	_amb = AudioStreamPlayer.new()
	_amb.name = "MenuAmb"
	_amb.bus = AudioBus.BUS_MUSIC
	track = TlaProgress.menu_track if has_original() else 0
	_load_track()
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
	d.timeout.connect(func() -> void:
		if _last_sound < 0:
			_play(_confirm_stream, -13.0, 0.92))
	add_child(d)
	d.start()

func has_original() -> bool:
	return ResourceLoader.exists(ORIGINAL, "AudioStreamMP3")

func _load_track() -> void:
	var music := load(TRACKS[track].path) as AudioStreamMP3
	var loop := music.duplicate() as AudioStreamMP3
	loop.loop = true
	_amb.stream = loop

func _start_amb() -> void:
	if _leaving or TlaProgress.menu_paused or _amb.playing or DisplayServer.get_name() == "headless":
		return
	_amb.play()
	_fade_in(1.8)

func _fade_in(duration:float) -> void:
	_amb.volume_db = -60.0
	_amb_tween = create_tween()
	_amb_tween.tween_property(_amb, "volume_db", TRACKS[track].gain, duration)

func toggle_music() -> void:
	if _leaving or _switching:
		return
	TlaProgress.set_radio(track, not TlaProgress.menu_paused)
	if _amb_tween and _amb_tween.is_valid():
		_amb_tween.kill()
	_amb.stream_paused = TlaProgress.menu_paused
	if not TlaProgress.menu_paused:
		if _amb.playing:
			_fade_in(0.25)
		else:
			_start_amb()

func switch_music() -> void:
	if _leaving or _switching or not has_original():
		return
	track = 1 - track
	TlaProgress.set_radio(track, TlaProgress.menu_paused)
	if _amb_tween and _amb_tween.is_valid():
		_amb_tween.kill()
	if not _amb.playing or _amb.stream_paused:
		_swap()
		return
	_switching = true
	_amb_tween = create_tween()
	_amb_tween.tween_property(_amb,"volume_db",-60.0,0.18)
	_amb_tween.tween_callback(_swap)

func _swap() -> void:
	_switching = false
	_amb.stop()
	_load_track()
	_start_amb()

func fade_out(duration: float) -> void:
	_leaving = true
	if _amb_tween != null and _amb_tween.is_valid():
		_amb_tween.kill()
	if duration <= 0.0 or not _amb.playing or _amb.stream_paused:
		_amb.stop()
		return
	_amb_tween = create_tween()
	_amb_tween.tween_property(_amb, "volume_db", -60.0, duration)
	_amb_tween.tween_callback(_amb.stop)

# 按键移动和页面初始焦点不能盖掉确认声。
func tick() -> void:
	# 设置页面第一次排版较慢时，自动聚焦也不能截断刚发生的确认音。
	if Engine.get_process_frames() != _sound_frame and Time.get_ticks_msec() - _last_sound >= 95:
		_play(_tick_stream, -12.0, 1.28)

func silence() -> void:
	_sfx.stop()

func confirm() -> void:
	_play(_confirm_stream, -6.0, 1.0)

func window() -> void:
	_play(_shop_stream, -8.0, 1.0)

func back() -> void:
	_play(_back_stream, -8.0, 0.9)

func tap(secret:bool) -> void:
	_play(_confirm_stream, -5.0, 0.85)
	if secret:
		get_tree().create_timer(0.23).timeout.connect(_answer)

func _answer() -> void:
	_play(_cat_stream, -10.0, 1.2)

func _play(stream: AudioStreamWAV, db: float, pitch: float) -> void:
	if _leaving or stream == null or _sfx == null or DisplayServer.get_name() == "headless":
		return
	_last_sound = Time.get_ticks_msec()
	_sound_frame = Engine.get_process_frames()
	if TlaProgress.menu_volume <= 0.0:
		_sfx.stop()
		return
	_sfx.stream = stream
	_sfx.volume_db = db - 4.0 + linear_to_db(TlaProgress.menu_volume)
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
