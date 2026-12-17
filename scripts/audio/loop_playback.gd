extends RefCounted

# 这些 WAV 没有内嵌循环标记。只设置运行时的播放区间，不修改原文件或采样。
# 各行依次是原始帧数、起点和终点。头尾各约 14 毫秒内找波形与斜率接近的位置。
const SEAMS := {
	"ambience.wav": Vector3i(264600, 523, 264149),
	"vehicle_car.wav": Vector3i(88200, 349, 87853),
	"vehicle_scooter.wav": Vector3i(88200, 187, 88062),
}
static var _cache := {}

static func load_wave(path: String) -> AudioStreamWAV:
	if _cache.has(path):
		var cached := (_cache[path] as WeakRef).get_ref() as AudioStreamWAV
		if cached != null:
			return cached
	if not ResourceLoader.exists(path, "AudioStream"):
		return null
	var source := load(path) as AudioStreamWAV
	if source == null or source.get_length() <= 0.0:
		return null
	if source.loop_mode == AudioStreamWAV.LOOP_FORWARD and source.loop_end > source.loop_begin:
		return source
	var wave := source.duplicate() as AudioStreamWAV
	var frames := roundi(source.get_length() * source.mix_rate)
	var seam: Vector3i = SEAMS.get(path.get_file(), Vector3i.ZERO)
	wave.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wave.loop_begin = 0
	wave.loop_end = frames
	if frames == seam.x and source.mix_rate == 44100 and not source.stereo:
		wave.loop_begin = seam.y
		wave.loop_end = seam.z
	# 同种车辆共用一份数据，最后一个播放器退出时仍能释放采样。
	_cache[path] = weakref(wave)
	return wave
