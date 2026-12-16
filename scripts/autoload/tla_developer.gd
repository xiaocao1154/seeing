extends Node

const REQUIRED_CLICKS := 5

var unlocked := false
var _clicks := 0
var _last_click := -1

func available() -> bool:
	return not OS.has_feature("public_rc") and bool(ProjectSettings.get_setting("tla/developer_mode/available", false))

func sandboxed() -> bool:
	if unlocked:
		return true
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--level=") or arg.begins_with("--shot="):
			return true
	return false

func version_text() -> String:
	return "V" + str(ProjectSettings.get_setting("application/config/version", "3.2-dev"))

func click_version(now_msec: int) -> bool:
	if not available() or unlocked:
		return unlocked
	var interval := float(ProjectSettings.get_setting("tla/developer_mode/click_interval_seconds", 1.0))
	if _last_click < 0 or now_msec - _last_click > roundi(interval * 1000.0):
		_clicks = 0
	_last_click = now_msec
	_clicks += 1
	unlocked = _clicks >= REQUIRED_CLICKS
	return unlocked
