extends Node

func _ready() -> void:
	if not OS.get_user_data_dir().contains("seeing-v5-save"):
		get_tree().quit(2)
		return
	var args := OS.get_cmdline_user_args()
	var id := int(args[1])
	if args[0] == "write":
		TlaProgress.select(id)
		TlaProgress.enter_level(id, true)
		TlaProgress.set_camera_motion(2)
		get_tree().quit()
		return
	if args[0] == "debug":
		var before := FileAccess.get_sha256(TlaProgress.SAVE_PATH)
		TlaDeveloper.unlocked = true
		TlaProgress.select(5)
		TlaProgress.mark_completed(2)
		var protected := not before.is_empty() and FileAccess.get_sha256(TlaProgress.SAVE_PATH) == before
		print("调试模式不改动正式进度：", protected)
		get_tree().quit(0 if protected else 1)
		return
	var menu := preload("res://scenes/main_menu.tscn").instantiate()
	add_child(menu)
	var resume := menu._buttons[1] as Button
	var ok := TlaProgress.selected_level == id and TlaProgress.resume_level == id \
		and not resume.disabled and TlaProgress.camera_motion == 2
	print("读盘后选关 %d，继续 %d，可按 %s，镜头 %d" % [TlaProgress.selected_level,
		TlaProgress.resume_level, not resume.disabled, TlaProgress.camera_motion])
	get_tree().quit(0 if ok else 1)
