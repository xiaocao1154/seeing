extends Control
class_name BlindMenuArt

const BACKDROP := "res://assets/menu/corridor.png"
const PERSON := "res://assets/menu/walker.png"
const SHADER := preload("res://shaders/menu_corridor.gdshader")
const FIGURE_KEY := preload("res://shaders/menu_figure_key.gdshader")
const ANCHOR := Vector2(829, 539)
var _walker: Node2D
var _elapsed := 0.0
var _motion_blend := 0.0

class Silhouette extends Node2D:
	func _draw() -> void:
		var black := Color("#101010")
		var crease := Color("#272727")
		# 临时剪影使用轮廓绘制，正式透明图放进资源目录后自动换上。
		draw_colored_polygon(PackedVector2Array([
			Vector2(-18,-111), Vector2(6,-111), Vector2(14,-81), Vector2(8,-53),
			Vector2(19,-16), Vector2(25,-4), Vector2(39,-3), Vector2(39,2),
			Vector2(18,4), Vector2(11,-2), Vector2(-5,-46), Vector2(-16,-28),
			Vector2(-31,-4), Vector2(-23,0), Vector2(-25,4), Vector2(-44,4),
			Vector2(-45,-2), Vector2(-29,-33), Vector2(-23,-66)
		]), black)
		draw_colored_polygon(PackedVector2Array([
			Vector2(-26,-151), Vector2(-18,-174), Vector2(1,-177), Vector2(13,-161),
			Vector2(9,-133), Vector2(14,-107), Vector2(6,-89), Vector2(-12,-90),
			Vector2(-25,-114), Vector2(-32,-130)
		]), black)
		draw_colored_polygon(PackedVector2Array([
			Vector2(-24,-174), Vector2(-17,-189), Vector2(-19,-199), Vector2(-12,-209),
			Vector2(1,-212), Vector2(13,-208), Vector2(16,-199), Vector2(21,-193),
			Vector2(15,-189), Vector2(14,-182), Vector2(7,-179), Vector2(2,-169)
		]), black)
		draw_colored_polygon(PackedVector2Array([
			Vector2(-24,-164), Vector2(-35,-160), Vector2(-41,-144), Vector2(-43,-123),
			Vector2(-35,-112), Vector2(-24,-116), Vector2(-22,-146)
		]), black)
		draw_polyline(PackedVector2Array([Vector2(2,-158), Vector2(8,-131), Vector2(30,-116)]), black, 9.0, true)
		draw_line(Vector2(29,-116), Vector2(112,2), black, 2.8, true)
		draw_line(Vector2(90,-30), Vector2(112,2), crease, 1.5, true)
		draw_polyline(PackedVector2Array([Vector2(-32,-153), Vector2(-37,-139), Vector2(-37,-125)]), crease, 1.0, true)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var corridor := _load_art(BACKDROP)
	if corridor == null:
		corridor = _load_art("res://assets/menu/corridor.webp")
	if corridor != null:
		var photo := TextureRect.new()
		photo.texture = corridor
		photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		photo.size = size
		photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(photo)
	else:
		var wall := ColorRect.new()
		wall.size = size
		wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mat := ShaderMaterial.new()
		mat.shader = SHADER
		wall.material = mat
		add_child(wall)

	_walker = Node2D.new()
	_walker.position = ANCHOR
	add_child(_walker)
	var person := _load_art(PERSON)
	if person != null:
		var sprite := Sprite2D.new()
		sprite.texture = person
		sprite.centered = false
		# 用户提供的是白底群像，保留原图，在菜单渲染时去掉白底。
		var group_portrait := person.get_width() == 1536 and person.get_height() == 1536
		var crop := Rect2(104, 182, 1344, 1120) if group_portrait else Rect2(Vector2.ZERO, person.get_size())
		var factor := 218.0 / crop.size.y
		sprite.scale = Vector2.ONE * factor
		sprite.position = Vector2(-crop.size.x * factor * 0.40, -218.0)
		if group_portrait:
			sprite.region_enabled = true
			sprite.region_rect = crop
			var key := ShaderMaterial.new()
			key.shader = FIGURE_KEY
			sprite.material = key
			_walker.position.y += 25.0
		_walker.add_child(sprite)
	else:
		_walker.add_child(Silhouette.new())

func _process(delta: float) -> void:
	if not TlaProgress.menu_motion:
		_walker.rotation = 0.0
		_motion_blend = 0.0
		return
	_elapsed += delta
	_motion_blend = move_toward(_motion_blend, 1.0, delta * 2.0)
	_walker.rotation = sin(_elapsed * 1.06) * 0.011 * _motion_blend

func _load_art(path: String) -> Texture2D:
	return load(path) as Texture2D if ResourceLoader.exists(path, "Texture2D") else null
