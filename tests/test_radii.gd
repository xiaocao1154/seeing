extends Node3D

# 平衡诊断：打印每种材质 × 轻/重敲的真实有效半径。
#
# 这个脚本存在的理由很具体——设计文档里写"金属轻敲 9.0m"，如果代码算出来是 7.2m，
# 玩家看到的和设计说的是两回事，而肉眼看截图是看不出来的。所以让代码自己报数。
#
# 运行：
#   Godot_v4.3-stable_win64_console.exe --headless --path . \
#       res://tests/test_radii.tscn

const MATERIALS: Array[StringName] = [&"metal", &"water", &"wood", &"carpet", &"foam"]

func _ready() -> void:
	var sonar := SonarSystem.new()
	add_child(sonar)
	var cfg: TlaPerceptionConfig = TlaConfig.perception
	print("=== STRIKE RADII (wave_speed=%.2f, tap_life=%.2f, heavy_life=%.2f, exponent=%.2f) ===" % [
		cfg.wave_speed, cfg.tap_lifetime, cfg.heavy_lifetime, cfg.heavy_absorption_exponent])
	print("%-8s %8s %8s %8s %8s %8s" % ["material", "mult", "light", "heavy", "ratio", "speed"])
	for id in MATERIALS:
		var mat := TlaConfig.get_material(id)
		var light := sonar.strike_radius(mat, false)
		var heavy := sonar.strike_radius(mat, true)
		var ratio := 0.0
		if light > 0.001:
			ratio = heavy / light
		# 与 _material_wave_speed 同一套兜底：scale <= 0 的材质不传播，波速退回基准值
		var scale := mat.ripple_delay_scale
		var speed := cfg.wave_speed
		if scale > 0.01:
			speed = cfg.wave_speed / scale
		print("%-8s %8.2f %8.2f %8.2f %8.2f %8.2f" % [
			String(id), mat.propagation_multiplier, light, heavy, ratio, speed])
	print("=== ring structure ===")
	for id in MATERIALS:
		var mat := TlaConfig.get_material(id)
		print("%-8s rings=%.1f width=%.2f brightness=%.2f" % [
			String(id), mat.ring_count, mat.ring_width, mat.edge_brightness])
	get_tree().quit(0)
