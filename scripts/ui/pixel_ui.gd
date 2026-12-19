extends RefCounted

# 沿用首页的夜色和窗灯。尺寸按视口统一计算，交互时不缩放字形。
const NIGHT := Color("#080e1e")
const INK := Color("#101b32")
const LINE := Color("#425373")
const PAPER := Color("#fff1d4")
const LAMP := Color("#ffd184")
const PIXEL := preload("res://fonts/pixel/fusion-pixel-12px-proportional-zh_hans.otf.woff2")
static var _pixel: Font

static func font() -> Font:
	if not TlaProgress.menu_pixel:
		return TlaFont.cjk()
	if _pixel == null:
		var face := FontVariation.new()
		face.base_font = PIXEL
		face.fallbacks = [TlaFont.cjk()]
		_pixel = face
	return _pixel

static func body(view: Vector2) -> int:
	var factor := clampf(minf(view.x / 1280.0, view.y / 720.0), 0.75, 2.0)
	return roundi(factor * (30 if TlaProgress.larger_text else 24))

static func box(fill: Color, edge: Color, pad := 0) -> StyleBoxFlat:
	var face := StyleBoxFlat.new()
	face.bg_color = fill
	face.border_color = edge
	face.set_border_width_all(2)
	face.anti_aliasing = false
	face.content_margin_left = pad
	face.content_margin_right = pad
	return face

# 替换同一控件的上一次动画，连按时旧动画不会让新提示突然消失。
static func appear(item: Control) -> void:
	if item.has_meta("opening"):
		var old: Tween = item.get_meta("opening")
		if old != null and old.is_valid():
			old.kill()
	item.modulate.a = 1.0
	if not TlaProgress.menu_motion:
		return
	var tw := item.create_tween()
	item.set_meta("opening", tw)
	item.modulate.a = 0.18
	tw.tween_property(item, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

static func stamp(canvas: Control, rows: Array, origin: Vector2, unit: int, ink: Color) -> void:
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x] == "#":
				canvas.draw_rect(Rect2(origin + Vector2(x, y) * unit, Vector2.ONE * unit), ink)

# 选中时光标向前走两格。反色与边框始终保留，关动效也能认出焦点。
static func button(b: Button, compact := false) -> void:
	b.add_theme_font_override("font", font())
	b.add_theme_font_size_override("font_size", 24)
	b.add_theme_color_override("font_color", PAPER)
	var inset := 12 if compact else 50
	b.add_theme_stylebox_override("normal", box(INK, LINE, inset))
	for state in ["hover", "pressed", "focus", "hover_pressed"]:
		b.add_theme_stylebox_override(state, box(LAMP, LAMP, inset))
		b.add_theme_color_override("font_" + state + "_color", INK)
	if compact:
		return
	var mark := Control.new()
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(mark)
	mark.position.x = 20
	mark.draw.connect(func() -> void:
		if b.has_focus() or b.is_hovered():
			stamp(mark, ["#..","##.","###","##.","#.."],Vector2(0, floorf(b.size.y * 0.5) - 8), 3, INK))
	var light := func() -> void:
		mark.queue_redraw()
		if TlaProgress.menu_motion:
			var tw := mark.create_tween()
			tw.tween_property(mark, "position:x", 20.0, 0.14).from(12.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	b.focus_entered.connect(light)
	b.mouse_entered.connect(light)
	b.focus_exited.connect(mark.queue_redraw)
	b.mouse_exited.connect(mark.queue_redraw)

# 标题栏里用同一扇亮窗和远处的屋顶呼应首页。
static func skyline(panel: Control, right: int) -> void:
	var x := int(panel.size.x) - right
	var lights := int(panel.get_meta("window_lights", 2))
	var y := 60
	panel.draw_rect(Rect2(24, y, panel.size.x - 48, 2), LINE)
	for h in [12, 18, 10, 26, 20, 8, 14]:
		panel.draw_rect(Rect2(x - 14, y - h, 14, h), LINE)
		if (h == 18 and lights >= 1) or (h == 26 and lights >= 2):
			panel.draw_rect(Rect2(x - 10, y - h + 5, 4, 4), LAMP)
		x -= 16
	stamp(panel, ["..##...",".##....","##.....","##....#","###..##",".#####.","..###.."], Vector2(x - 21, y - 35), 3, LAMP)

# 每个面板复用一个播放器。暂停中也能播，跟随总音量及界面音效，不借用空间声道。
const SOUNDS := {
	"open": preload("res://assets/audio/interface/open.wav"),
	"close": preload("res://assets/audio/interface/close.wav"),
	"move": preload("res://assets/audio/interface/move.wav"),
	"paper": preload("res://assets/audio/interface/paper.wav"),
}

static func sound(host: Node, cue: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var speaker := host.get_node_or_null("InterfaceSound") as AudioStreamPlayer
	if TlaProgress.menu_volume <= 0.0:
		if speaker:
			speaker.stop()
		return
	if not speaker:
		speaker = AudioStreamPlayer.new()
		speaker.name = "InterfaceSound"
		speaker.process_mode = Node.PROCESS_MODE_ALWAYS
		host.add_child(speaker)
	if cue == "move" and speaker.playing:
		return
	speaker.stream = SOUNDS[cue]
	speaker.volume_db = (-19.0 if cue == "move" else -15.0) + linear_to_db(TlaProgress.menu_volume)
	speaker.play()

static func light_windows(panel: Control) -> void:
	if panel.has_meta("lamps"):
		var old: Tween = panel.get_meta("lamps")
		if old != null and old.is_valid():
			old.kill()
	panel.set_meta("window_lights", 2)
	panel.queue_redraw()
	if not TlaProgress.menu_motion:
		return
	panel.set_meta("window_lights", 0)
	var tw := panel.create_tween()
	panel.set_meta("lamps", tw)
	for count in [1, 2]:
		tw.tween_interval(0.13)
		tw.tween_callback(func() -> void:
			panel.set_meta("window_lights", count)
			panel.queue_redraw())
