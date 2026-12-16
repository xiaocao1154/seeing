extends Node

# 新项目数据入口：所有参数来自 .tres；兜底值只在资产缺失时启用并告警。

const MATERIAL_PATHS: Dictionary = {
	&"concrete": "res://resources/materials/concrete.tres",
	&"metal": "res://resources/materials/metal.tres",
	&"wood": "res://resources/materials/wood.tres",
	&"carpet": "res://resources/materials/carpet.tres",
	&"foam": "res://resources/materials/foam.tres",
	&"water": "res://resources/materials/water.tres",
}
const PERCEPTION_PATH := "res://resources/perception/default.tres"
const VISUAL_PATH := "res://resources/visual/default.tres"

var materials: Dictionary = {}
var perception: TlaPerceptionConfig
var visual: TlaVisualConfig

func _ready() -> void:
	reload()

func reload() -> void:
	materials.clear()
	for id in MATERIAL_PATHS.keys():
		var res: TlaMaterialAcoustic = null
		var path: String = MATERIAL_PATHS[id]
		if ResourceLoader.exists(path):
			res = ResourceLoader.load(path) as TlaMaterialAcoustic
		if res == null:
			push_warning("材质资产缺失，使用兜底值：%s" % path)
			res = _fallback_material(id)
		materials[id] = res

	perception = null
	if ResourceLoader.exists(PERCEPTION_PATH):
		perception = ResourceLoader.load(PERCEPTION_PATH) as TlaPerceptionConfig
	if perception == null:
		push_warning("感知资产缺失，使用兜底值")
		perception = TlaPerceptionConfig.new()

	visual = null
	if ResourceLoader.exists(VISUAL_PATH):
		visual = ResourceLoader.load(VISUAL_PATH) as TlaVisualConfig
	if visual == null:
		push_warning("视觉资产缺失，使用兜底值")
		visual = TlaVisualConfig.new()

func get_material(material_id: StringName) -> TlaMaterialAcoustic:
	var res = materials.get(material_id)
	if res == null:
		return materials.get(&"wood") as TlaMaterialAcoustic
	return res as TlaMaterialAcoustic

func _fallback_material(id: StringName) -> TlaMaterialAcoustic:
	var m := TlaMaterialAcoustic.new()
	m.material_id = id
	match id:
		&"metal":
			m.display_name = "金属"; m.propagation_multiplier = 3.0; m.edge_brightness = 0.85
		&"carpet":
			m.display_name = "地毯"; m.propagation_multiplier = 0.4; m.edge_brightness = 0.28
		&"foam":
			m.display_name = "吸音棉"; m.propagation_multiplier = 0.0; m.edge_brightness = 0.0; m.dark_visibility = 0.0
		&"water":
			m.display_name = "水"; m.propagation_multiplier = 1.5; m.edge_brightness = 0.62
		_:
			m.display_name = "木材"; m.propagation_multiplier = 1.0; m.edge_brightness = 0.5
	m.sonar_tint = Color("#4A9FB5")
	return m
