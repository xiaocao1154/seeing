extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	for name in ["01_initial.png", "02_strike.png", "03_exit.png"]:
		var path: String = "res://shots/" + name
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img == null:
			print("[INSPECT] FAIL load ", name)
			continue
		var w := img.get_width()
		var h := img.get_height()
		var lit := 0
		var sampled := 0
		var maxv := 0.0
		for y in range(0, h, 2):
			for x in range(0, w, 2):
				var c := img.get_pixel(x, y)
				var v := maxf(c.r, maxf(c.g, c.b))
				if v > 0.03:
					lit += 1
				sampled += 1
				maxv = maxf(maxv, v)
		var center := img.get_pixel(w / 2, h / 2)
		var gold := 0
		for y in range(0, h, 2):
			for x in range(0, w, 2):
				var c := img.get_pixel(x, y)
				if c.r > 0.35 and c.g > 0.25 and c.b < c.r * 0.7:
					gold += 1
		print("[INSPECT] %s size=%dx%d lit_ratio=%.2f%% max=%.2f center=(%.2f,%.2f,%.2f) gold_px=%d" % [
			name, w, h, 100.0 * float(lit) / float(sampled), maxv, center.r, center.g, center.b, gold
		])
	quit()
