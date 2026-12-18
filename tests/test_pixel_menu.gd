extends Node

var errors := 0
var menu
var touch := false

func _ready() -> void:
	call_deferred("_run")

func check(ok:bool, what:String) -> void:
	if not ok:
		errors += 1
		push_error(what)

func wait_ticks(n:int) -> void:
	for i in n:
		await get_tree().process_frame

func snap(label:String) -> void:
	await wait_ticks(14)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://.godot/pixel_"+label+("_touch" if touch else "")+".png")

func _key(code:Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	get_window().push_input(event)
	var release := event.duplicate() as InputEventKey
	release.pressed = false
	get_window().push_input(release)

func _click(target:Control) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = target.get_global_rect().get_center()
	event.global_position = event.position
	event.pressed = true
	get_window().push_input(event)
	var release := event.duplicate() as InputEventMouseButton
	release.pressed = false
	get_window().push_input(release)

func _option(prefix:String) -> Button:
	for button in menu._page_body.find_children("*","Button",true,false):
		if button.text.begins_with(prefix):
			return button
	return null

func _check_sound(name_start:String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var sfx:AudioStreamPlayer = menu._audio._sfx
	check(sfx.playing and sfx.stream.resource_path.get_file().begins_with(name_start),"声音不符 "+name_start)
	var peak := -100.0
	for i in 10:
		await get_tree().process_frame
		peak=maxf(peak,AudioServer.get_bus_peak_volume_left_db(0,0))
	print(name_start," 总线峰值 ",peak)
	check(peak > -60, "未收到声音 "+name_start)

func _run() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/.godot/seeing-v5-save-"):
		get_tree().quit(2)
		return
	TlaProgress.set_radio(0,false)
	TlaProgress.set_menu_options(0.85,0,true,false)
	TlaProgress.set_menu_motion(true)
	touch = TlaInput.touch_enabled()
	if DisplayServer.get_name() != "headless":
		get_window().mode = Window.MODE_WINDOWED
		await wait_ticks(2)
		get_window().size = Vector2i(844,390) if touch else Vector2i(1280,720)
		await wait_ticks(5)
	menu = load("res://scenes/main_menu.tscn").instantiate()
	add_child(menu)
	await wait_ticks(26)
	await snap("home")
	for b in menu._buttons:
		if b.visible:
			check(get_viewport().get_visible_rect().encloses(b.get_global_rect()),"菜单按钮出界 "+b.text)
	# 只在测试期间静音背景，排除把音乐当作按钮声音。
	var music := AudioServer.get_bus_index(AudioBus.BUS_MUSIC)
	AudioServer.set_bus_mute(music,true)
	await wait_ticks(10)
	_key(KEY_DOWN)
	check(menu._buttons[2].has_focus(),"方向键跳过无存档的继续")
	await _check_sound("strike_plastic")
	_key(KEY_ENTER)
	await _check_sound("strike_wood")
	check(menu._page.visible,"回车进入设置")
	await snap("settings")
	_key(KEY_ESCAPE)
	await _check_sound("touch_read")
	check(not menu._page.visible and menu._buttons[2].has_focus(),"返回焦点")
	menu._buttons[0].grab_focus()
	menu._buttons[0].pressed.emit()
	await snap("days")
	check(menu._chapter_buttons[0].text.contains("下楼") and menu._chapter_buttons.back().text.contains("周末"),"同时保留第一章和周末入口")
	menu._close_page()
	for i in 3:
		if touch:
			_click(menu._home.get_node("TapCane"))
		else:
			_key(KEY_J)
		await wait_ticks(6)
	check(menu._tip.text.contains("它也在听"),"三次轻敲缺少回应")
	await snap("cat")
	_click(menu._home.get_node("Shop"))
	check(menu._art._window>0,"点击店铺应有回应")
	await snap("shop")
	AudioServer.set_bus_mute(music,false)
	await _radio_checks()
	menu._open_settings()
	var slider := menu._page_body.find_child("MenuVolume",true,false) as HSlider
	slider.value = 0
	menu._audio.confirm()
	check(not menu._audio._sfx.playing,"菜单静音")
	slider.value = 0.55
	for key in ["街景","菜单字体","首页高对比","菜单动效"]:
		var option := _option(key)
		check(option != null,"设置缺失 "+key)
		if option:
			option.pressed.emit()
	menu._close_page()
	await snap("contrast")
	var state := preload("res://scripts/autoload/tla_progress.gd").new()
	state._load()
	check(is_equal_approx(state.menu_volume,0.55) and state.menu_weather==1 and not state.menu_pixel and state.menu_contrast and not state.menu_motion,"菜单偏好存取")
	state.free()
	var tick:float=menu._art._time
	await wait_ticks(12)
	check(tick==menu._art._time,"禁用动效")
	TlaProgress.set_menu_options(0.85,0,true,false)
	TlaProgress.set_menu_motion(true)
	menu._audio.fade_out(0.1)
	await get_tree().create_timer(0.16).timeout
	check(not menu._audio._amb.playing,"离开前停播音乐")
	menu.queue_free()
	await wait_ticks(8)
	print("菜单检查失败 ",errors)
	get_tree().quit(1 if errors else 0)

func _radio_checks() -> void:
	var radio := menu.find_child("Radio",true,false) as Button
	var site := menu.find_child("Website",true,false) as Button
	check(site.tooltip_text == "https://the-last-axiom.pages.dev/" and site.is_visible_in_tree(),"官网入口和地址")
	if touch:
		_click(radio)
	else:
		_key(KEY_M)
	await snap("radio")
	check(menu._page_title.text == "晚风电台","电台入口")
	var audio := menu._audio as MenuAudio
	var player := audio._amb
	check(audio.track == 0 and player.stream.get_length() > 210.0 and player.stream.loop,"默认钢琴曲和循环")
	var pause := menu._page_body.find_child("PlayPause",true,false) as Button
	if pause == null:
		check(false,"缺少电台按钮")
		return
	_click(pause)
	await wait_ticks(4)
	var position := player.get_playback_position()
	await wait_ticks(10)
	check(TlaProgress.menu_paused and absf(player.get_playback_position()-position)<0.08,"音乐暂停")
	var saved := preload("res://scripts/autoload/tla_progress.gd").new()
	saved._load()
	check(saved.menu_paused,"记住暂停")
	saved.free()
	_click(pause)
	await wait_ticks(12)
	if DisplayServer.get_name() != "headless":
		check(player.playing and not player.stream_paused and player.get_playback_position()>position,"原位继续播放")
	var swap := menu._page_body.find_child("SwitchTrack",true,false) as Button
	if audio.has_original():
		_click(swap)
		await get_tree().create_timer(0.45).timeout
		check(audio.track==1 and player.stream.get_length()<110.0,"换回原曲")
		_click(swap)
		await get_tree().create_timer(0.45).timeout
		check(audio.track==0 and player.stream.get_length()>210.0,"切回新曲")
	var volume := menu._page_body.find_child("RadioVolume",true,false) as HSlider
	volume.value = 0.0
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index(AudioBus.BUS_MUSIC)),"独立静音")
	volume.value = 1.0
	menu._close_page()
