extends Node

# 事件总线：敲击射线结果从这里发出，声呐系统订阅。
# conduction_finished：金属管波头抵达远端时发出，用于触发远端显影与出口提示。
# system_message：需要 HUD 立即播报的一句话（如共鸣锁解除）。

signal strike_hit(world_position, surface_normal, collider, is_heavy)
# 脚步：玩家每迈一步发出一次。
#   intensity 0..1，跑起来更重。
#   material_id 脚下地面的材质。这一步是 v2 加的——走在水泥地和走在
#   地毯上，脚步声必须不一样。之前只有强度一个参数，所以整局游戏
#   只有一种"噗噗"的鞋底声，那是游戏里最明显的"假"。
signal footstep(intensity, material_id)
signal conduction_finished(far_point)
signal system_message(text, priority)
# 通关：出口 Area 触发。level_id 用于决定是自动进下一关还是停在通关画面。
signal level_completed(level_id, marker_style)
# 死亡：隐藏危险物触发。reason 是一句给玩家看的死因。
# kind 是死法类别（open_manhole / live_wire / falling_sign / vehicle / fall），
# 音频层靠它选音效——"掉进井里"和"被车撞"必须是两个完全不同的声音，
# 因为它们是两种完全不同的死。
signal player_died(reason, kind)
# 剧情关过场台词：由 CutsceneDirector 发出，HUD 用大号字幕显示。
signal story_line(text, duration)
signal story_phase(phase)
# 当前行动状态：walk / trail / tap / heavy / read。HUD 右下角亮一下就淡出，
# 不做常驻仪表盘——常驻就变成"状态条"，而这个游戏没有状态条。
signal action_changed(state)
signal tactile_feedback(text: String)
# 解锁一条记录：HUD 右上角极淡地闪一行，Tab 面板里能看到全文。
signal note_added(title)
# 当前目标变化：进关时给一句，HUD 左上角亮 8 秒后淡出。
signal goal_changed(text)

# ── v2 新增：身体的反馈 ──
# 撞到东西。之前只有文字和镜头抖动，完全没有声音——
# 在一个靠听觉理解世界的游戏里，撞墙没声音是致命的破绽。
#   kind: "wall" | "trip" | "vehicle"
#   severity: 0..1，冲击强度
signal impact_hit(kind, severity)
signal market_contact(zone: StringName)
# 摸读开始：手指碰到触摸牌的那一刻。
# 这是"停下来读"唯一的声音证据，玩家靠它确认"我摸到东西了"。
signal touch_read_started()
# 门锁 / 把手操作。
signal latch_operated()
# 玻璃被敲：不是普通材质，需要单独的一层高频长尾。
signal glass_knocked(world_position, is_heavy)
# 序列锁的进度：敲对了第 step 步（从 1 开始），total 是总步数。
# 音频层会把进度编码成音高——这是让这个谜题对看不见的玩家也可解的唯一办法。
signal lock_step(step, total)
# 序列锁敲错 / 超时。
signal lock_failed()
