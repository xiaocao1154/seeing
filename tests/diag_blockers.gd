extends Node3D

# 诊断：列出每关"正前方中轴线上"挡路的碰撞盒。
# 玩家半径约 0.35m，眼睛 1.65m。凡是与 z ∈ [-0.4, 0.4] 且 y ∈ [0.1, 1.8]
# 相交的静态盒，都是玩家沿中轴线直走会撞上的东西。

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	_scan("1-1", Level11Builder.new())
	_scan("1-2", Level12Builder.new())
	_scan("1-3", Level13Builder.new())
	_scan("1-4", Level14Builder.new())
	_scan("1-5", Level15Builder.new())
	_scan("STORY", StoryBlindSidewalk.new())
	get_tree().quit(0)

func _scan(label: String, builder: StructureBuilder) -> void:
	add_child(builder)
	builder.build()
	var blockers: Array = []
	for body in builder.find_children("*", "StaticBody3D", true, false):
		if not (body is StaticBody3D):
			continue
		for cs in body.get_children():
			if not (cs is CollisionShape3D):
				continue
			var box := (cs as CollisionShape3D).shape as BoxShape3D
			if box == null:
				continue
			var s := box.size
			var lo := Vector3(1e9, 1e9, 1e9)
			var hi := Vector3(-1e9, -1e9, -1e9)
			for dx in [-1.0, 1.0]:
				for dy in [-1.0, 1.0]:
					for dz in [-1.0, 1.0]:
						var p := (body as StaticBody3D).to_global(
							Vector3(dx * s.x * 0.5, dy * s.y * 0.5, dz * s.z * 0.5))
						lo = Vector3(minf(lo.x, p.x), minf(lo.y, p.y), minf(lo.z, p.z))
						hi = Vector3(maxf(hi.x, p.x), maxf(hi.y, p.y), maxf(hi.z, p.z))
			if lo.z <= 0.40 and hi.z >= -0.40 and lo.y <= 1.80 and hi.y >= 0.10:
				blockers.append({
					"x": lo.x,
					"name": (body as StaticBody3D).name,
					"range": "[x %.2f..%.2f z %.2f..%.2f y %.2f..%.2f]" % [lo.x, hi.x, lo.z, hi.z, lo.y, hi.y],
				})
	blockers.sort_custom(func(a, b): return a["x"] < b["x"])
	print("=== %s  中轴线障碍 %d 个 ===" % [label, blockers.size()])
	for b in blockers:
		print("  %-24s %s" % [b["name"], b["range"]])
