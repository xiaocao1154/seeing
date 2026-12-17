extends LifeLevel
class_name Level32Builder

const BUDGET := 12
const CATEGORIES: Array[StringName] = [&"tofu", &"vegetable"]
const MARKET_LOOP := preload("res://assets/audio/ambience.wav")
const HOSTILE_AUDIO := "res://assets/audio/life/dont_push_me.wav"
const Seat := preload("res://scripts/props/rest_seat.gd")
const TEMP_TABLE_AT := Vector3(43.0, 0.51, -7.65)
const TOUCH_REACH := 1.55

var inventory: Dictionary:
	get:
		var carried := {}
		for category in _owned:
			var item := _owned[category] as LifeItem
			if item.place == LifeItem.Place.CARRIED:
				carried[category] = item.identity
		return carried
var cash := BUDGET
var _owned: Dictionary = {}
var _stall_items: Dictionary = {}
var _table: StaticBody3D
var _table_item: LifeItem
var _last_touch: Node3D
var _checklist: BrailleChecklist
var _was_interrupted := false
var _counter_stage: Dictionary = {}
var _pending_purchase := ""
var _hostile_spent := false
var _encounter_armed := false
var _helped := false
var _other_shopper: CrowdWalker
var _shopper_greeted := false

func build() -> void:
	start_life(12, "买豆腐和一份叶菜。", "今晚煮豆腐汤。菜要摸过、问清价再买。")
	if perception.player != null:
		_checklist = BrailleChecklist.new()
		perception.player.add_child(_checklist)
		perception.player.checklist = _checklist
	start = Vector3(1.7, 0.08, -5.0)
	floor_patch("市场地面", 24, 0, 53, 25, &"concrete")
	wall("市场北界", 24, -12.5, 53, 0.22)
	wall("市场南界", 24, 12.5, 53, 0.22)
	wall("市场起点界", -2.5, 0, 0.22, 25)
	wall("市场东界", 50.5, 0, 0.22, 25)
	# 门洞间隔七米。靠墙入口通向安静一侧，主入口正对人流和摊位。
	wall("入口中墙", 7.0, -1.45, 0.25, 4.0, &"wood")
	wall("入口北墙", 7.0, -9.5, 0.25, 6.0, &"wood")
	wall("入口南墙", 7.0, 7.55, 0.25, 9.9, &"wood")
	wall("摊区隔墙", 23, -2.7, 21, 0.3, &"wood")
	wall("北边靠墙通道", 26.0, -10.4, 20, 0.26, &"wood")
	_add_structure("堆叠空筐", Vector3(17.7, 0.15, 1.2), Vector3(1.30, 0.30, 0.65), &"wood")
	counter("主摊抢手菜", 23.8, 4.7)
	counter("暂时没人的空摊", 31.1, 8.6)
	_add_stall("tofu_main", Vector3(16.8, 0, 5.0), &"tofu", "豆腐", 6)
	_add_stall("tofu_quiet", Vector3(20.0, 0, -7.8), &"tofu", "豆腐", 4)
	_add_stall("veg_sold", Vector3(24.0, 0, 6.7), &"vegetable", "小青菜", -1)
	_add_stall("veg_main", Vector3(33.0, 0, 3.6), &"vegetable", "嫩生菜", 7)
	_add_stall("veg_quiet", Vector3(37.0, 0, -6.2), &"vegetable", "油麦菜", 5)
	_table = counter("出口旁的暂放台", TEMP_TABLE_AT.x, TEMP_TABLE_AT.z)
	interaction(_table, Vector3.ZERO, "暂放或拿回食材", use_table)
	var bag := counter("市场出口打包台", 47.0, -4.0)
	interaction(bag, Vector3.ZERO, "整理购物袋", checkout)
	_other_shopper = walker_at(&"passerby", Vector3(44, 0, 0.4), Vector3(46, 0, 0.4), 0.4, 0.3, func() -> void:
		if inventory.size() < CATEGORIES.size():
			answer("有人在找安静的侧门。先把自己的东西买齐吧。")
			return
		_helped = true
		answer("你说：沿左边的墙走，绕过第一个豆腐摊，那边有个侧门。", 4.3))
	var bench := _add_structure("靠墙长椅", Vector3(12.0, 0.24, -7.8), Vector3(1.30, 0.48, 0.65), &"wood")
	var seat := Seat.new()
	add_child(seat)
	seat.setup(self, bench)
	sign_at("市场清单牌", Vector3(3.1, 1.25, -5.65), "摸清单", func() -> void: answer(information(), 4.2))
	walker_at(&"passerby", Vector3(11, 0, 3.2), Vector3(23, 0, 3.2), 1.1, 0.28, func() -> void:
		answer("青菜摊在前面两排。便宜的豆腐在安静那侧，贴墙走。"))
	walker_at(&"busy", Vector3(27, 0, 1.15), Vector3(34, 0, 1.15), 1.45, 0.63, func() -> void:
		answer("抱歉，我手上拿满了。问前面摊主吧。"))
	walker_at(&"helper", Vector3(24, 0, -5.3), Vector3(41, 0, -5.3), 0.82, 0.32, func() -> void:
		condition.confirm(0.91, true)
		answer("小青菜卖完了。做汤的话，靠墙那摊的油麦菜也行。"))
	var crowd := walker_at(&"passerby", Vector3(14, 0, 1.95), Vector3(33, 0, 1.95), 1.15, 0.18, func() -> void:
		answer("前边人多。要是不急，靠另一侧过去。"))
	_encounter_armed = randi_range(0, 5) == 0
	crowd.body_entered.connect(_occasional_encounter.bind(crowd))
	_background_at(Vector3(25, 1.0, 4.4))
	finish_geometry()

func _background_at(at: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	AudioBus.build()
	var local := AudioStreamPlayer3D.new()
	var market_file := "res://assets/audio/ambience.wav"
	local.stream = load(market_file) as AudioStream if ResourceLoader.exists(market_file, "AudioStream") else MARKET_LOOP
	local.bus = AudioBus.BUS_ZONES
	local.set_meta("orientation_hint", "摊位旁的交谈声")
	local.unit_size = 4.5
	local.max_distance = 16.0
	local.volume_db = -24.0
	add_child(local)
	local.global_position = at
	local.finished.connect(local.play)
	local.play()

func _add_stall(key: String, at: Vector3, category: StringName, food: String, cost: int) -> void:
	var stall := counter(key, at.x, at.z)
	var texture := "四四方方，摸得到包装接缝。" if category == &"tofu" else "手底下能摸到带水的叶脉。"
	var item := LifeItem.new(category, food, texture)
	if cost >= 0:
		_stall_items[stall] = item
	interaction(stall, Vector3.ZERO, "摸商品 / 问价 / 购买", use_stall.bind(key, item, cost))

func use_stall(key: String, item: LifeItem, cost: int) -> void:
	condition.confirm(0.95, true)
	if cost < 0:
		answer("摊主：小青菜卖完了。隔壁的生菜，或者靠墙的油麦菜，煮汤都行。", 4.4)
		return
	if _owned.has(item.category):
		answer("这一样已经买到了。")
		return
	var stage: int = int(_counter_stage.get(key, 0))
	if stage == 0:
		_counter_stage[key] = 1
		TlaEvents.touch_read_started.emit()
		answer("%s 再按 E 向摊主问商品和价格。" % item.texture)
		_pending_purchase = ""
		return
	if stage == 1 or _pending_purchase != key:
		_pending_purchase = key
		_counter_stage[key] = 2
		answer("摊主：%s %d 元。还剩 %d 元。要买就再按 E。" % [item.identity, cost, cash], 4.1)
		return
	var minimum_other := 0 if _owned.size() > 0 else (5 if item.category == &"tofu" else 4)
	if cash < cost:
		answer("钱不够这份。另一侧还有摊，可以去问问。", 4.1)
		return
	if cash - cost < minimum_other:
		answer("这样另一样的钱可能不够。去另一侧问问，那里也有摊。", 4.1)
		return
	cash -= cost
	_owned[item.category] = item
	item.take()
	_pending_purchase = ""
	TlaEvents.latch_operated.emit()
	answer("接过%s，放进了随身袋。还剩 %d 元。" % [item.identity, cash], 2.8)
	if _owned.size() == CATEGORIES.size():
		_thought_note = "两样齐了。去最里面的出口，把袋子收好。"

func update_touch(player: FirstPersonPlayer) -> void:
	if not Input.is_action_pressed("trail") or _selected.is_empty() or player.checklist_open():
		_last_touch = null
		return
	var target := _selected.get("object") as Node3D
	if not is_instance_valid(target) or target == _last_touch:
		return
	var hand := player.global_position + Vector3.UP * 1.10
	var surface := target.global_position + Vector3.UP * 0.51
	if hand.distance_to(surface) > TOUCH_REACH or not perception.can_reach(hand, surface, target as CollisionObject3D):
		_last_touch = null
		return
	_last_touch = target
	var item := _table_item if target == _table else _stall_items.get(target) as LifeItem
	if item == null or (target != _table and item.place != LifeItem.Place.ON_SHELF):
		return
	TlaEvents.touch_read_started.emit()
	condition.confirm(0.85, true)
	answer(item.texture)

func use_table() -> void:
	if _table_item != null:
		var item := _table_item
		item.take()
		_table_item = null
		answer("拿回了%s。" % item.identity)
		return
	for category in CATEGORIES:
		var item := _owned.get(category) as LifeItem
		if item != null and item.place == LifeItem.Place.CARRIED:
			_table_item = item
			item.set_down()
			answer("把%s放在台上。再按 E 就能拿回来。" % item.identity)
			return
	answer("摸到空台面。这里可以暂放手里的食材。")

func update_life(delta: float) -> void:
	if not _shopper_greeted and is_instance_valid(_other_shopper) and not _helped \
			and inventory.size() == CATEGORIES.size() and perception.input_available():
		var eye := perception.player.head_camera.global_position
		var voice_at := _other_shopper.global_position + Vector3.UP * 1.35
		if eye.distance_to(voice_at) <= 2.7 and perception.can_reach(eye, voice_at):
			_shopper_greeted = true
			answer("旁边有人问：你知道哪边的出口人少一点吗？", 3.6)
	if not is_instance_valid(_checklist):
		return
	_checklist.update_memory(delta)
	var interrupted := perception.interruption > 0.0
	if interrupted and not _was_interrupted:
		_checklist.distract()
	_was_interrupted = interrupted

func thought_text() -> String:
	if is_instance_valid(_checklist) and (_owned.size() < CATEGORIES.size() or _checklist.visible):
		var remembered := _checklist.remembered()
		if not remembered.is_empty():
			return remembered
	return _thought_note

func checkout() -> void:
	if inventory.size() != CATEGORIES.size():
		answer(information(), 4.5)
		return
	var vegetables := _owned[&"vegetable"] as LifeItem
	for category in CATEGORIES:
		var item := _owned[category] as LifeItem
		item.deliver()
	TlaNotes.remember("市场：买齐豆腐和%s，剩 %d 元。" % [vegetables.identity, cash])
	finish_task("买齐了。刚才指的路，我自己也记住了。" if _helped else "袋子拎稳了。今天回去做汤。")

func _occasional_encounter(body: Node3D, walker: CrowdWalker) -> void:
	if not _encounter_armed or _hostile_spent or body != perception.player:
		return
	if not perception.interrupt(walker.position):
		return
	_hostile_spent = true
	var away := (body.position - walker.position).slide(Vector3.UP).normalized()
	perception.player.velocity += away * 1.25
	var clip := load(HOSTILE_AUDIO) as AudioStream if ResourceLoader.exists(HOSTILE_AUDIO, "AudioStream") else null
	cue(walker.position + Vector3.UP, clip)
	answer("你干嘛？你眼睛瞎呀！", 2.5)

func information() -> String:
	if _table_item != null:
		return "%s还在出口旁的暂放台上。" % _table_item.identity
	var items: Array[String] = []
	for category in CATEGORIES:
		if not _owned.has(category):
			items.append("豆腐" if category == &"tofu" else "一份叶菜")
	return "两样齐了。去最里面的出口打包。" if items.is_empty() else "还差%s。手里有 %d 元。" % ["、".join(items), cash]

func environment_at(p: Vector3) -> Vector2:
	if p.x < 8.0:
		return Vector2(0.19, 0.74)
	if p.z < -2.8:
		return Vector2(0.19, 0.64)
	return Vector2(0.95 if p.x < 36.0 else 0.38, 0.22)

func tactile_location(p: Vector3) -> Vector3:
	var z := -6.0 if p.z < -2.7 else 1.4
	if absf(p.z - z) <= 0.35:
		return Vector3(snappedf(p.x, 0.24), 0.026, z)
	return Vector3.INF
