extends RefCounted
class_name TlaFont

# 自带可随游戏分发的简体中文字体，菜单、心声和三维门牌共用同一字重。
const CJK_PATH := "res://fonts/NotoSansSC.ttf"
static var _regular: Font

static func cjk() -> Font:
	if _regular != null:
		return _regular
	var f: Font = load(CJK_PATH) as Font
	if f == null:
		push_warning("[TlaFont] 内嵌字体加载失败，回退系统字体")
		var fallback := SystemFont.new()
		fallback.font_names = PackedStringArray(["Microsoft YaHei", "SimHei", "sans-serif"])
		return fallback
	# 该可变字体默认字重为 100，正文按常规字重 400 渲染。
	var variation := FontVariation.new()
	var weight := TextServerManager.get_primary_interface().name_to_tag("wght")
	variation.base_font = f
	variation.variation_opentype = {weight: 400.0}
	_regular = variation
	return _regular
