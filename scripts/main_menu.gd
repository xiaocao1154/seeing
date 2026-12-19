extends Control

const DESIGN_SIZE := Vector2(1280, 720)
const PIXEL := preload("res://fonts/pixel/fusion-pixel-12px-proportional-zh_hans.otf.woff2")
const WEBSITE := "https://the-last-axiom.pages.dev/"
const Deck := preload("res://scripts/ui/menu_deck.gd")
const Choice := preload("res://scripts/ui/menu_choice.gd")
const Evening := preload("res://scripts/ui/menu_evening.gd")
const INK := Color("#131c34")
const WHITE := Color("#fff1d4")
const SOFT := Color("#d7e3f4")
const MUTED := Color("#a9bdd6")
const GOLD := Color("#ffd184")
var _art: Evening
var _tip: Label
var _tip_timer: Timer
var _stage: Control
var _home: Control
var _page: Control
var _page_title: Label
var _page_body: VBoxContainer
var _page_scroll: ScrollContainer
var _back: Button
var _fade: ColorRect
var _buttons: Array[Button] = []
var _chapter_buttons: Array[Button] = []
var _return_focus: Control
var _audio: MenuAudio
var _starting := false
var _touch := false
var _transition: Tween

func _ready() -> void:
	_touch = TlaInput.touch_enabled()
	get_window().title = "盲"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var bg := ColorRect.new()
	bg.color = Color("#080e1e")
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_stage = Control.new()
	_stage.size = DESIGN_SIZE
	add_child(_stage)
	_art = Evening.new()
	_art.size = DESIGN_SIZE
	_stage.add_child(_art)
	_tip_timer = Timer.new()
	_tip_timer.one_shot = true
	add_child(_tip_timer)
	_tip_timer.timeout.connect(_refresh_tip)
	_build_home()
	_build_page()
	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.size = DESIGN_SIZE
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_fade)
	_fade.hide()

	_audio = MenuAudio.new()
	add_child(_audio)
	resized.connect(_layout)
	_layout()
	_buttons[0].grab_focus()

func _layout() -> void:
	var ratio := minf(size.x / DESIGN_SIZE.x, size.y / DESIGN_SIZE.y)
	_stage.scale = Vector2.ONE * ratio
	_stage.position = (size - DESIGN_SIZE * ratio) * 0.5

func _build_home() -> void:
	_home = Control.new()
	_home.size = DESIGN_SIZE
	_home.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_home)
	# 选项保持原有索引，空存档时不展示不可用的「继续」。
	var resume_ok := TlaProgress.playable_levels().has(TlaProgress.resume_level)
	var top := 178 if _touch else (232 if resume_ok else 258)
	var box := VBoxContainer.new()
	box.position = Vector2(106,top)
	box.size.x = 332 if _touch else 282
	box.add_theme_constant_override("separation", 4 if _touch else 5)
	_home.add_child(box)
	var title := _put_label(_home, "盲", Vector2(107,-6 if _touch else 12),108 if _touch else 144, WHITE)
	title.add_theme_font_override("font", PIXEL)
	title.texture_filter = TEXTURE_FILTER_NEAREST
	var word := _put_label(_home,"S E E I N G",Vector2(109,119 if _touch else 183),24,GOLD)
	word.add_theme_font_override("font",PIXEL)
	_home.draw.connect(_logo)
	var choices := [
		["开始游戏",_choose_day],
		["继续游戏",func() -> void: _start(TlaProgress.resume_level,false)],
		["游戏设置",_open_settings], ["操作说明",_open_controls],
		["章节选择",_open_chapters], ["我的记录",_open_archives],
		["切换全屏",_toggle_fullscreen] if OS.has_feature("web") else ["退出游戏", get_tree().quit]]
	for i in choices.size():
		var b := _button(box,choices[i][0],choices[i][1],i)
		b.custom_minimum_size.y = 62 if _touch else 48
		if i == 1 and not resume_ok:
			b.disabled = true
			b.hide()
		_buttons.append(b)
	_rule(_home, Rect2(74,652,1132,2),Color("33415a"))
	_put_label(_home,"建议佩戴耳机",Vector2(126,668),24 if _touch else 20,SOFT)
	var footer := HBoxContainer.new()
	footer.position = Vector2(300,657)
	footer.add_theme_constant_override("separation",8)
	_home.add_child(footer)
	var radio := _footer_button(footer,"晚风电台",_radio)
	radio.name = "Radio"
	radio.add_theme_color_override("font_color",GOLD)
	radio.tooltip_text = "M  ·  选曲、暂停和音量"
	var site := _footer_button(footer,"前往官网",_website)
	site.name = "Website"
	site.tooltip_text = WEBSITE
	_footer_button(footer,"制作与致谢",_credits)
	if not _touch:
		_put_label(_home,"↑ ↓  选择    回车  确认",Vector2(835,669),18,SOFT)
	var version := _put_label(_home, TlaDeveloper.version_text() if TlaDeveloper.available() else "V5 · 预览", Vector2(1066,669),20,MUTED)
	version.name = "VersionLabel"
	if TlaDeveloper.available():
		version.mouse_filter = Control.MOUSE_FILTER_STOP
		version.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
				if TlaDeveloper.click_version(Time.get_ticks_msec()):
					version.text = "F1 · 通透"
		)
	var hit := Button.new()
	hit.name = "TapCane"
	hit.flat = true
	hit.focus_mode = FOCUS_NONE
	hit.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	hit.position = Vector2(762,310)
	hit.size = Vector2(398,335)
	for kind in ["normal","hover","pressed"]:
		hit.add_theme_stylebox_override(kind,StyleBoxEmpty.new())
	_home.add_child(hit)
	hit.pressed.connect(_tap)
	var shop := hit.duplicate(0) as Button
	shop.name = "Shop"
	shop.position = Vector2(1000,15)
	shop.size = Vector2(280,295)
	_home.add_child(shop)
	shop.pressed.connect(_wave)
	_tip = _put_label(_home,"",Vector2(790,592),24,WHITE)
	_tip.size.x = 322
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_refresh_tip()
	_refresh_style()

func _logo() -> void:
	var x := 228 if _touch else 265
	var y := 66 if _touch else 108
	for i in 3:
		var radius := 3+i*3
		for j in range(-radius,radius+1):
			var dx := roundi(sqrt(2*radius*radius-j*j))
			_home.draw_rect(Rect2(x+dx*5,y+j*5,5,5),GOLD)
	for j in 8:
		for i in 9:
			if ["001111100","010000010","100000001","100000001","111000111","111000111","111000111","011000110"][j][i]=="1":
				_home.draw_rect(Rect2(83+3*i,672+3*j,3,3),GOLD)

func _refresh_tip() -> void:
	_tip.text = "点一下，轻敲盲杖" if _touch else "J   轻敲盲杖"

func _wave() -> void:
	if not _starting and not _page.visible:
		_art.wave()
		_audio.window()

func _tap() -> void:
	if _starting or _page.visible:
		return
	var found:bool = _art.tap()
	_audio.tap(found)
	if found:
		_tip.text = "它也在听。"
		_tip_timer.start(2.5)

func _refresh_style() -> void:
	for b in _buttons:
		var highlight := WHITE if TlaProgress.menu_contrast else GOLD
		b.add_theme_font_override("font",_font())
		b.add_theme_color_override("font_color",WHITE if TlaProgress.menu_contrast else SOFT)
		b.add_theme_color_override("font_hover_color",INK if b.has_focus() else WHITE)
		for key in ["normal","hover","pressed","disabled","focus"]:
			var bg := Color.TRANSPARENT
			if key=="focus":
				bg = highlight
			elif TlaProgress.menu_contrast:
				bg = Color("070a13")
			var style := _style(bg,bg,0)
			style.content_margin_left = 79 if _touch else 68
			b.add_theme_stylebox_override(key,style)
	_art.queue_redraw()

func _font() -> Font:
	return PIXEL if TlaProgress.menu_pixel else TlaFont.cjk()

func _footer_button(parent: HBoxContainer, title: String, action: Callable) -> Button:
	var button := _button(parent,title,action)
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.custom_minimum_size = Vector2(178 if _touch else 158,56)
	button.add_theme_stylebox_override("normal",_style(Color.TRANSPARENT,Color.TRANSPARENT,0))
	button.add_theme_font_size_override("font_size",24 if _touch else 20)
	return button

func _website() -> void:
	# 保持在点击事件里直接打开，避免浏览器把延迟调用当成自动弹窗。
	if _starting:
		return
	if OS.shell_open(WEBSITE) != OK:
		_open_page("前往官网")
		_page_line("浏览器没能打开，请在浏览器中输入下面的网址。",WHITE)
		_page_line(WEBSITE,GOLD)

func _radio() -> void:
	if _starting:
		return
	_open_page("晚风电台")
	var deck := Deck.new()
	deck.audio = _audio
	_page_body.add_child(deck)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",12)
	_page_body.add_child(row)
	var pause := _button(row, "继续播放" if TlaProgress.menu_paused else "暂停播放", Callable())
	pause.name = "PlayPause"
	pause.alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause.pressed.connect(func() -> void:
		_audio.toggle_music()
		pause.text = "继续播放" if TlaProgress.menu_paused else "暂停播放"
		deck.queue_redraw())
	if _audio.has_original():
		var swap := _button(row,"切换曲目",_audio.switch_music)
		swap.name = "SwitchTrack"
		swap.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var slider := _slider("音乐音量",0,1,0.05,TlaProgress.mix.music,func(value:float) -> void:
		TlaProgress.set_comfort("music",value)
		deck.queue_redraw())
	slider.name = "RadioVolume"
	slider.custom_minimum_size.y = 56 if _touch else 38
	_style_sliders()
	_page_line("音乐只在菜单播放。暂停后，仍能听见盲杖和按键声。",SOFT)
	_page_line("钢琴曲  ·  Kevin MacLeod    /    CC BY 4.0",MUTED)
	pause.grab_focus()

func _toggle_fullscreen() -> void:
	var win := get_window()
	win.mode = Window.MODE_WINDOWED if win.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN

func _credits() -> void:
	_open_page("制作与致谢")
	_page_line("《盲》     小草  ·  策划与创作", WHITE)
	_page_line("谢谢在课堂上第一次拿起盲杖的老师和同学。你们停步、折返和问路的地方，后来都成了我重新想这条街的理由。", SOFT)
	_page_line("特别感谢每一位愿意分享出行经验、指出设计不足的玩家。", SOFT)
	_page_line("技术支持    Godot 4.3  ·  Codex 辅助开发与测试", WHITE)
	_page_line("字体    Fusion Pixel Font · Noto Sans SC  ·  SIL 开放字体许可", SOFT)
	_page_line("开场钢琴曲    Meditation Impromptu 01 · Kevin MacLeod",WHITE)
	_page_line("incompetech.com/music/royalty-free/index.html?isrc=USUAN1100163",SOFT)
	_page_line("原曲未剪辑，采用 CC BY 4.0 许可    https://creativecommons.org/licenses/by/4.0/",SOFT)
	_page_line("声音    原有录音与音效，界面提示音由项目合成。发行包另使用 Soundza 的过街提示声与市场人声。", SOFT)
	_page_line("这是一位虚构人物的故事，无法概括每位视障者的生活。", WHITE)
	_page_line("引擎及第三方声明    godotengine.org/license", MUTED)

func _build_page() -> void:
	_page = Control.new()
	_page.size = DESIGN_SIZE
	_stage.add_child(_page)
	_rule(_page, Rect2(Vector2.ZERO, DESIGN_SIZE), Color(0.03, 0.03, 0.03, 0.88))
	var panel := Panel.new()
	panel.position = Vector2(145, 20) if _touch else Vector2(234, 42)
	panel.size = Vector2(990, 680) if _touch else Vector2(812, 636)
	panel.add_theme_stylebox_override("panel", _style(Color("#101b32"), Color("#617393"), 0))
	_page.add_child(panel)
	_page_title = _put_label(panel, "", Vector2(37, 17), 36, GOLD)
	_page_title.add_theme_font_override("font", _font())
	_rule(panel, Rect2(36, 77, panel.size.x - 72, 1), Color("#42516a"))
	_page_scroll = ScrollContainer.new()
	_page_scroll.position = Vector2(35, 93)
	_page_scroll.size = Vector2(920, 478) if _touch else Vector2(742, 461)
	_page_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_page_scroll.follow_focus = true
	panel.add_child(_page_scroll)
	_page_body = VBoxContainer.new()
	_page_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page_body.add_theme_constant_override("separation", 8)
	_page_scroll.add_child(_page_body)
	var nav := HBoxContainer.new()
	nav.position = Vector2(37, 586 if _touch else 566)
	nav.size.x = 260 if _touch else 148
	panel.add_child(nav)
	_back = _button(nav, "返回" if _touch else "返回   Esc", _close_page)
	_page.hide()

func _unhandled_input(event: InputEvent) -> void:
	if _starting:
		return
	if not _page.visible and event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_M:
		_radio()
		get_viewport().set_input_as_handled()
	if not _page.visible and event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_J:
		_tap()
		get_viewport().set_input_as_handled()
	if not _page.visible and event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_K:
		_wave()
		get_viewport().set_input_as_handled()
	if _page.visible and event is InputEventKey and event.pressed and event.keycode in [KEY_PAGEDOWN,KEY_PAGEUP]:
		_page_scroll.scroll_vertical += (1 if event.keycode==KEY_PAGEDOWN else -1)*310
		get_viewport().set_input_as_handled()
	if _page.visible and _chapter_buttons.is_empty() and event is InputEventKey and event.pressed and event.keycode in [KEY_UP,KEY_DOWN] and _page_title.text not in ["游戏设置","晚风电台"]:
		_page_scroll.scroll_vertical += 62 if event.keycode==KEY_DOWN else -62
		get_viewport().set_input_as_handled()
	if _page.visible and event.is_action_pressed("ui_cancel"):
		_close_page()
		get_viewport().set_input_as_handled()

func _appear(layer: Control) -> void:
	if _transition and _transition.is_valid():
		_transition.kill()
	layer.modulate.a = 1.0
	if TlaProgress.menu_motion:
		_transition = create_tween()
		_transition.tween_property(layer,"modulate:a",1.0,0.14).from(0.3)

func _open_page(title: String) -> void:
	_return_focus = get_viewport().gui_get_focus_owner()
	_chapter_buttons.clear()
	for item in _page_body.get_children():
		_page_body.remove_child(item)
		item.queue_free()
	_page_title.text = title
	_home.hide()
	_art.set_process(false)
	_page.show()
	_appear(_page)
	_page_scroll.set_deferred("scroll_vertical", 0)
	_back.grab_focus()

func _close_page() -> void:
	_audio.back()
	_page.hide()
	_home.show()
	_appear(_home)
	_art.set_process(true)
	if is_instance_valid(_return_focus):
		_return_focus.grab_focus()
	else:
		_buttons[0].grab_focus()

func _choose_day() -> void:
	if TlaProgress.is_lite():
		_start(1, true)
		return
	_open_page("今天想做什么？")
	_page_line("第一次来？从家门口出发，听听盲杖落在不同地面的声音。", SOFT)
	_chapter_buttons.append(_button(_page_body, "故事起点  ·  第一章  下楼", func() -> void: _start(1, true)))
	_page_line("或挑一天，去社区走走。", SOFT)
	var days := GridContainer.new()
	days.columns = 2
	days.add_theme_constant_override("h_separation", 12)
	days.add_theme_constant_override("v_separation", 8)
	_page_body.add_child(days)
	for id in [14, 15, 16, 17, 18, 20]:
		var button := _button(days, TlaProgress.level_title(id), func() -> void: _start(id, true))
		_chapter_buttons.append(button)
	_chapter_buttons.append(_button(_page_body, "连着玩  ·  那些周末", func() -> void: _start(17, true, true)))
	_page_line("周末连玩从买菜和登记开始，最后赴一场长桌饭。中途可以续玩。", SOFT)
	_chapter_buttons[0].grab_focus()

func _open_chapters() -> void:
	_open_page("章节选择")
	for id: int in TlaProgress.playable_levels():
		if id == 1 or (id == 100 and not TlaProgress.is_lite()):
			_page_line("第一章   下楼" if id == 1 else "第二章   上街", MUTED)
		elif id == 11:
			_page_line("第三章   恢复生活", MUTED)
		elif id == TlaProgress.NEIGHBORHOOD_LEVEL:
			_page_line("社区  ·  自由走访", MUTED)
		var complete: bool = TlaProgress.is_completed(id) or (id == 100 and TlaProgress.story_completed)
		var text := TlaProgress.level_title(id) + ("     已完成" if complete else "")
		_chapter_buttons.append(_button(_page_body, text, func() -> void: _start(id, true)))
	if not _chapter_buttons.is_empty():
		_chapter_buttons[0].grab_focus()

func _open_archives() -> void:
	_open_page("我的记录")
	for i in range(TlaNotes.NOTES.size()):
		var entry: Dictionary = TlaNotes.NOTES[i]
		if TlaNotes.is_unlocked(i):
			_page_line(String(entry["title"]), WHITE)
			_page_line(String(entry["body"]), SOFT)
		else:
			_page_line("%03d   — — —" % (i + 1), MUTED)
	if not TlaNotes.found.is_empty():
		_page_line("摸到过的东西", WHITE)
		for line in TlaNotes.found:
			_page_line(line, SOFT)

func _open_controls() -> void:
	_open_page("操作说明")
	if _touch:
		_page_line("横过手机，左下摇杆走路，空白处滑动转头。在社区，摇杆推出圆圈可以加速。", WHITE)
		_page_line("点轻敲、重敲听远近。按住扫探、摸探或聆听，同时滑动就能转身。靠近门牌或人，点互动。", SOFT)
		_page_line("点更多找回想、记录和清单。在清单上按住滑动摸读，点收起换回盲杖。", SOFT)
		_page_line("遇到推搡或封路，可以点更多里的定位，重新摸听周围，再点一次确认。", SOFT)
		_page_line("周日长桌饭，听到两下敲桌声可以回敲两下，也可以摸桌沿找两个布结。", SOFT)
		return
	for line: String in [
		"W A S D / 方向键    移动     鼠标    转动视角",
		"左键 / J    轻敲       右键 / K    重敲",
		"按住 X    盲杖扫探     按住 C    摸探 / 扶边",
		"社区    按住 B 抬臂防护     H 将购物袋收进背包或取出",
		"E    摸读 / 问路",
		"朝声音按住 Q    专注聆听",
		"F    回想任务和摸过的地标",
		"被推偏或遇到封路时    V    整理 / 确认朝向    Shift+V    暂放",
		"Shift    跑步（真实模式和第三章）",
		"G    清单 / 盲杖（社区和 3-2）。手持清单时，右键开合，按住左键滑动摸读。",
		"Tab    我的记录     Esc    暂停     F11    全屏 / 窗口",
	]:
		_page_line(line, SOFT)

func _open_settings() -> void:
	_open_page("游戏设置")
	preload("res://scripts/ui/comfort_settings.gd").fill(_page_body, _touch)
	var larger := _button(_page_body, "加大提示文字    " + ("开" if TlaProgress.larger_text else "关"), Callable())
	larger.pressed.connect(func() -> void:
		TlaProgress.toggle_larger_text()
		larger.text = "加大提示文字    " + ("开" if TlaProgress.larger_text else "关"))
	var menu_volume := _slider("界面音效",0,1,0.05,TlaProgress.menu_volume,func(v:float) -> void:
		TlaProgress.set_menu_options(v,TlaProgress.menu_weather,TlaProgress.menu_pixel,TlaProgress.menu_contrast)
		if v <= 0:
			_audio.silence()
		else:
			_audio.tick())
	menu_volume.name = "MenuVolume"
	var weather := _button(_page_body, _weather_text(), Callable())
	weather.pressed.connect(func() -> void:
		TlaProgress.set_menu_options(TlaProgress.menu_volume,(TlaProgress.menu_weather+1)%3,TlaProgress.menu_pixel,TlaProgress.menu_contrast)
		weather.text = _weather_text()
		_art.queue_redraw())
	var font := _button(_page_body,"界面字体    "+("像素" if TlaProgress.menu_pixel else "清晰"),Callable())
	font.pressed.connect(func() -> void:
		TlaProgress.set_menu_options(TlaProgress.menu_volume,TlaProgress.menu_weather,not TlaProgress.menu_pixel,TlaProgress.menu_contrast)
		font.text = "界面字体    "+("像素" if TlaProgress.menu_pixel else "清晰")
		_refresh_style()
		_page_title.add_theme_font_override("font",_font())
		for caption in _page_body.find_children("*","Label",true,false):
			caption.add_theme_font_override("font",_font())
		_back.add_theme_font_override("font",_font())
		for node in _page_body.find_children("*","Button",true,false):
			node.add_theme_font_override("font",_font()))
	var contrast := _button(_page_body,"首页高对比    "+("开" if TlaProgress.menu_contrast else "关"),Callable())
	contrast.pressed.connect(func() -> void:
		TlaProgress.set_menu_options(TlaProgress.menu_volume,TlaProgress.menu_weather,TlaProgress.menu_pixel,not TlaProgress.menu_contrast)
		contrast.text = "首页高对比    "+("开" if TlaProgress.menu_contrast else "关")
		_refresh_style())
	var realism := _button(_page_body, "", Callable())
	realism.text = "真实模式    " + ("开" if TlaProgress.realism else "关")
	realism.pressed.connect(func() -> void:
		TlaProgress.set_realism(not TlaProgress.realism)
		TlaInjury.set_realism(TlaProgress.realism)
		realism.text = "真实模式    " + ("开" if TlaProgress.realism else "关")
	)
	var motion := _button(_page_body, "", Callable())
	motion.text = "界面动效    " + ("开" if TlaProgress.menu_motion else "关")
	motion.pressed.connect(func() -> void:
		TlaProgress.set_menu_motion(not TlaProgress.menu_motion)
		_art.queue_redraw()
		motion.text = "界面动效    " + ("开" if TlaProgress.menu_motion else "关")
	)
	_slider("视野范围", 60.0, 95.0, 1.0, TlaProgress.camera_fov, func(v: float) -> void:
		TlaProgress.set_camera_preferences(TlaProgress.stable_camera, TlaProgress.center_dot, v))
	var camera := _button(_page_body, "镜头动效    " + TlaProgress.camera_motion_label(), Callable())
	camera.tooltip_text = "点击切换镜头动效：关闭、低、中、高。"
	camera.pressed.connect(func() -> void:
		TlaProgress.set_camera_motion((TlaProgress.camera_motion + 1) % TlaProgress.CAMERA_MOTION_LABELS.size())
		camera.text = "镜头动效    " + TlaProgress.camera_motion_label())
	var center := _button(_page_body, "", Callable())
	center.text = "中央参照点    " + ("开" if TlaProgress.center_dot else "关")
	center.pressed.connect(func() -> void:
		TlaProgress.set_camera_preferences(TlaProgress.stable_camera, not TlaProgress.center_dot, TlaProgress.camera_fov)
		center.text = "中央参照点    " + ("开" if TlaProgress.center_dot else "关"))
	_style_sliders()
	(_page_body.get_child(0).get_node("Adjust") as HSlider).grab_focus()

func _style_sliders() -> void:
	for child in _page_body.find_children("*","HSlider",true,false):
		var slider := child as HSlider
		for key in ["slider","grabber_area","grabber_area_highlight"]:
			var track := StyleBoxFlat.new()
			track.bg_color = Color("3b5072") if key=="slider" else (WHITE if key=="grabber_area_highlight" else GOLD)
			track.content_margin_top = 6
			track.content_margin_bottom = 6
			slider.add_theme_stylebox_override(key,track)
		var focus_box := StyleBoxFlat.new()
		focus_box.draw_center = false
		focus_box.border_color = GOLD
		focus_box.set_border_width_all(2)
		slider.add_theme_stylebox_override("focus",focus_box)
		slider.focus_entered.connect(func() -> void: _audio.tick())
		if slider.name != "MenuVolume":
			slider.value_changed.connect(func(_value:float) -> void: _audio.tick())


func _weather_text() -> String:
	return "街景    " + ["细雨","流萤","晴夜"][TlaProgress.menu_weather]

func _slider(text: String, minimum: float, maximum: float, step: float, value: float, callback: Callable) -> HSlider:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 68 if _touch else 46
	row.add_theme_constant_override("separation", 18)
	_page_body.add_child(row)
	var label := _make_label(text, 24, WHITE)
	label.custom_minimum_size.x = 232 if _touch else 208
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.value = value
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.scrollable = false
	var describe := func(v:float) -> void:
		label.text = text + ("   %d%%" % roundi(v*100.0) if maximum==1.0 else "   %d°" % roundi(v))
	describe.call(value)
	slider.value_changed.connect(describe)
	slider.value_changed.connect(callback)
	row.add_child(slider)
	return slider

func _start(level_id: int, fresh: bool, weekend_start := false) -> void:
	if _starting or not TlaProgress.playable_levels().has(level_id):
		return
	_starting = true
	_audio.fade_out(0.25 if TlaProgress.menu_motion else 0.0)
	TlaProgress.select(level_id)
	TlaProgress.enter_level(level_id, fresh, weekend_start)
	_home.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for item in _buttons + _chapter_buttons:
		item.disabled = true
	_back.disabled = true
	if not TlaProgress.menu_motion:
		get_tree().change_scene_to_file("res://scenes/main.tscn")
		return
	_fade.modulate.a = 0.0
	_fade.show()
	var tween := create_tween()
	tween.tween_property(_fade, "modulate:a", 1.0, 0.32)
	tween.tween_callback(func() -> void: get_tree().change_scene_to_file("res://scenes/main.tscn"))

func _button(parent: Container, text: String, callback: Callable, slot := -1) -> Button:
	var b:Button = Button.new() if slot < 0 else Choice.new()
	if slot >= 0:
		b.slot = slot
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 72 if _touch else 44)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_override("font", _font())
	b.add_theme_font_size_override("font_size", 36 if slot>=0 and _touch else 24)
	b.add_theme_color_override("font_color", SOFT)
	b.add_theme_color_override("font_focus_color", INK)
	b.add_theme_color_override("font_hover_color", INK)
	b.add_theme_color_override("font_pressed_color", INK)
	b.add_theme_color_override("font_disabled_color", Color("#73716d"))
	b.add_theme_stylebox_override("normal", _style(Color("#172741"), Color("#304561"), 0))
	b.add_theme_stylebox_override("focus", _style(GOLD, GOLD, 0))
	b.add_theme_stylebox_override("hover", _style(GOLD, GOLD, 0))
	b.add_theme_stylebox_override("pressed", _style(WHITE, WHITE, 0))
	b.add_theme_stylebox_override("disabled", _style(Color("#121212"), Color("#343434"), 22))
	if slot >= 0:
		b.focus_exited.connect(func() -> void: b.add_theme_color_override("font_hover_color",WHITE))
	b.focus_entered.connect(func() -> void:
		if slot >= 0:
			b.add_theme_color_override("font_hover_color",INK)
		if _audio != null and is_node_ready():
			_audio.tick()
	)
	b.mouse_entered.connect(func() -> void:
		if not b.disabled and not _touch:
			b.grab_focus()
	)
	b.pressed.connect(func() -> void:
		if _audio != null and b != _back:
			_audio.confirm()
		if callback.is_valid():
			callback.call()
	)
	parent.add_child(b)
	return b

func _style(color: Color, border: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 22
	style.content_margin_right = 18
	return style

func _page_line(text: String, color: Color) -> void:
	var label := _make_label(text, 26 if _touch else 20, color)
	label.custom_minimum_size.y = 27
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_page_body.add_child(label)

func _put_label(parent: Control, text: String, pos: Vector2, font_size: int, color: Color) -> Label:
	var label := _make_label(text, font_size, color)
	label.position = pos
	parent.add_child(label)
	return label

func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", _font())
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

func _rule(parent: Control, rect: Rect2, color: Color) -> void:
	var line := ColorRect.new()
	line.position = rect.position
	line.size = rect.size
	line.color = color
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)
