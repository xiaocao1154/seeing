extends LifeLevel

# 两个小院共用生活关的感知、交互、回想和存档。没有倒计时，漏掉一步可以原路返回。
const KNOCK := preload("res://assets/audio/strike_wood_light_1.wav")
const DRYING_RACK := 21
var rail: StaticBody3D
var baskets: StaticBody3D
var guarded := false
var swept := false
var has_bag := false
var double_side := 1
var _felt := 0
var _bags := {}
var _next_sound := 1.2
var _knocks_left := 0
var _side := -1
var _end: StaticBody3D

func _init(id: int) -> void:
	level_id = id

func build() -> void:
	start_life(level_id, information(), thought_text())
	floor_patch("院门石板", 2, 0, 4, 8.4, &"concrete")
	floor_patch("木廊", 7, 0, 6, 8.4, &"wood")
	floor_patch("院尾石板", 11, 0, 2, 8.4, &"concrete")
	wall("院门", 0, 0, 0.2, 8.4)
	wall("里墙", 12, 0, 0.2, 8.4)
	for side in [-1, 1]:
		var edge := wall("院墙", 6, side * 4.1, 12, 0.2, &"wood")
		register_landmark(edge, StringName("yard_%d" % side), "长木墙", "院子")
	if level_id == DRYING_RACK:
		perception.player.guard_enabled = true
		rail = _add_structure("晾衣架横杆", Vector3(4, 1.40, 0), Vector3(0.15, 0.13, 2.5), &"metal")
		rail.set_meta("upper_hazard", "晾衣杆")
		for side in [-1, 1]:
			_add_structure("架脚", Vector3(4, 0.68, side * 1.20), Vector3(0.1, 1.36, 0.1), &"metal")
		baskets = _add_structure("一排矮藤筐", Vector3(7.4, 0.19, 0), Vector3(0.7, 0.38, 4.9), &"wood")
		_end = counter("收衣台", 10.9, 0)
		interaction(_end, Vector3(-0.6, 0.54, 0), "收衣服", _collect)
	else:
		# 第二次回来，摊主换边摆摊。一个存档内重开同一轮时保持位置。
		double_side = -1 if TlaProgress.is_completed(level_id) else 1
		_end = counter("姐姐的柜台", 0.8, 0)
		start.x = 2.25
		interaction(_end, Vector3(0.6, 0.54, 0), "把布袋递给姐姐", _deliver)
		for side in [-1, 1]:
			var stall := counter("取货台", 6.6, side * 1.9)
			var bag := _add_structure("布袋", stall.position + Vector3(0, 0.74, 0), Vector3(0.64, 0.46, 0.48), &"carpet")
			_bags[side] = bag
			interaction(bag, Vector3(-0.32, 0.09, 0), "摸一摸袋口", _feel.bind(side))
	finish_geometry()

func update_touch(player: FirstPersonPlayer) -> void:
	if level_id != DRYING_RACK:
		return
	if not guarded and player.guarding:
		for i in player.get_slide_collision_count():
			var hit := player.get_slide_collision(i)
			if hit.get_collider() == rail and hit.get_normal().dot(player.global_basis.z) > 0.5:
				guarded = true
				_advance()
				break
	if not swept and Input.is_action_pressed("sweep") and player.active_touch.contact_body == baskets:
		swept = true
		_advance()

func _advance() -> void:
	task = information()
	TlaEvents.goal_changed.emit(task)

func _collect() -> void:
	if guarded and swept:
		finish_task("衣服收好了。下次遇到晾衣架，我知道怎样先试一试了。")
	else:
		answer("还差一步，转身回来试试。" + information(), 5.5)

func _feel(side: int) -> void:
	if has_bag:
		answer(information())
	elif side != double_side:
		answer("只有一个结，是别人的。再听听另一个摊。")
	elif _felt != side:
		_felt = side
		_selected["hint"] = "提起双结布袋"
		_advance()
		answer("摸到了两个结。再按 E 取走。")
	else:
		has_bag = true
		var bag := _bags[side] as StaticBody3D
		_points.erase(_selected)
		_selected = {}
		bag.queue_free()
		_next_sound = 0.2
		_advance()

func _deliver() -> void:
	if has_bag:
		finish_task("姐姐接过了汤料。她说，下次还照旧，咱家的袋子系两个结。")
	else:
		answer(information(), 4.5)

func update_life(delta: float) -> void:
	_next_sound -= delta
	if _next_sound > 0:
		return
	if level_id == DRYING_RACK or has_bag:
		if has_bag or (guarded and swept):
			cue(_end.position + Vector3.UP * 0.75)
		_next_sound = 3.1
		return
	if _knocks_left == 0:
		_side *= -1
		_knocks_left = 2 if _side == double_side else 1
	var bag := _bags[_side] as StaticBody3D
	cue(bag.position + Vector3.UP * 0.3, KNOCK, -10.5)
	_knocks_left -= 1
	_next_sound = 0.30 if _knocks_left > 0 else 2.0

func information() -> String:
	if level_id == DRYING_RACK:
		if not guarded:
			return "按住 B，面向晾衣杆慢慢贴近，试到横杆再从旁边绕。"
		if not swept:
			return "从横杆旁绕到木廊，按住 X，扫到脚边的矮筐。"
		return "从矮筐与木墙之间绕过，听铃声去收衣台，按 E 收衣服。"
	if has_bag:
		return "回院门，听铃声找到柜台。按 E 把袋子交给姐姐。"
	if _felt == double_side:
		return "两个结都摸到了。在这个摊再按 E，取走布袋。"
	return "木廊两侧各有一个摊。听敲两下的，靠近按 E 摸袋结。"

func thought_text() -> String:
	if level_id == DRYING_RACK:
		if not guarded:
			return "按住 B 试横杆。" if not TlaInput.touch_enabled() else "按住「护身」试横杆。"
		return "绕过筐，去铃响处收衣服。" if swept else "绕过横杆，按住 X 探矮筐。"
	if has_bag:
		return "转身。姐姐在铃响的柜台。"
	return "两个结。再按 E 取。" if _felt == double_side else "敲两声，袋口两个结。靠近按 E。"
