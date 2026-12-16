extends RefCounted
class_name LifeItem

enum Place { ON_SHELF, CARRIED, ON_TABLE, DELIVERED }

var category: StringName
var identity: String
var texture: String
var place := Place.ON_SHELF

func _init(item_category: StringName, item_identity: String, item_texture: String) -> void:
	category = item_category
	identity = item_identity
	texture = item_texture

func take() -> void:
	place = Place.CARRIED

func set_down() -> void:
	place = Place.ON_TABLE

func deliver() -> void:
	place = Place.DELIVERED
