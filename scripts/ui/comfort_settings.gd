extends RefCounted

const UI := preload("res://scripts/ui/pixel_ui.gd")

# 菜单和关内共用，环境音单独调低也能听到路口和脚步。
static func fill(parent: VBoxContainer, large: bool) -> void:
	for pair in [["master", "总音量"], ["music", "菜单音乐"], ["ambience", "环境底声"], ["cues", "脚步与线索"], ["look", "转头灵敏度"]]:
		_row(parent, pair[0], pair[1], large)

static func _row(parent: VBoxContainer, key: String, title: String, large: bool) -> void:
	var row := HBoxContainer.new()
	row.name = "Volume_" + key
	row.custom_minimum_size.y = 68 if large else 42
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var caption := Label.new()
	caption.add_theme_font_override("font", UI.font())
	caption.add_theme_font_size_override("font_size", 24)
	caption.custom_minimum_size.x = 232 if large else 208
	caption.add_theme_color_override("font_color", UI.PAPER)
	row.add_child(caption)
	var slider := HSlider.new()
	slider.name = "Adjust"
	slider.min_value = 0.5 if key == "look" else 0.0
	slider.max_value = 3.0 if key == "look" else 1.0
	slider.step = 0.05
	slider.value = TlaProgress.look_scale if key == "look" else TlaProgress.mix[key]
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size.y = 56 if large else 36
	slider.scrollable = false
	caption.text = "%s   %d%%" % [title, roundi(slider.value * 100)]
	for style in ["slider", "grabber_area", "grabber_area_highlight"]:
		var bar := StyleBoxFlat.new()
		bar.bg_color = UI.LINE if style == "slider" else UI.LAMP
		bar.anti_aliasing = false
		bar.content_margin_top = 6 if large else 4
		bar.content_margin_bottom = bar.content_margin_top
		slider.add_theme_stylebox_override(style, bar)
	slider.value_changed.connect(func(v: float) -> void:
		caption.text = "%s   %d%%" % [title, roundi(v * 100)]
		TlaProgress.set_comfort(key, v))
	row.add_child(slider)
