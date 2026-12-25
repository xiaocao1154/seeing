extends RefCounted

# 0 是开始页总览。暂停中按关卡筛选，避免教玩家使用当前拿不到的物件。
static func rows(id: int, touch: bool) -> Array:
	var all := id == 0
	var community := id in TlaProgress.COMMUNITY_LEVELS
	var life := community or id in [11, 12, 13] or id in TlaProgress.PRACTICE_LEVELS
	var market := id in [15, 17]
	var lines := []
	if all:
		lines.append(["暂停", "点「本关操作」查看当前能用的动作。"] if touch else ["I", "打开本关操作，暂停计时。再按一次继续。"])
	if id == 1:
		lines.append(["互动" if touch else "E", "靠近铃，摇一下。转身听余音，再敲敲身边的墙。"])
	if id == 21:
		lines.append(["护身" if touch else "B", "按住迎面试横杆，松手后从旁边绕过。"])
		lines.append(["扫探" if touch else "X", "绕过横杆，扫到脚边矮筐，再贴墙绕行。"])
	if id == 22:
		lines.append(["互动" if touch else "E", "听敲两下的摊，摸结，再按一次取袋。转身回铃响的柜台。"])
	if market:
		lines.append(["互动" if touch else "E", "在外摊摸竹筐，问摊主能不能留菜。"])
		lines.append(["摔倒后", "北门值班台能求助。先问，确认才收费。"])
	if id == 20:
		lines.append(["轻敲" if touch else "J", "听到桌边敲两下，试试回敲两下。"])
	lines.append(["摇杆", "推着走，滑动空白处转头。"] if touch else ["WASD", "方向键也能走。移动鼠标转头。"])
	lines.append(["推远", "把摇杆推出圆圈加速，收回中心急停。"] if touch else ["Shift", "按住加速。开阔处跑，拐弯前松开。"])
	if not touch:
		lines.append(["空格", "按住急停。松开后可继续走。"])
		lines.append(["逗号 / 句号", "向左 / 向右转。按住可以连续转身。"])
		lines.append(["R", "抬头或低头后回到平视，朝向不变。"])
	lines.append(["轻敲 / 重敲", "轻敲试近处，重敲听更远的回声。"] if touch else ["J / K", "轻敲 / 重敲。也能用鼠标左键 / 右键。"])
	lines.append(["扫探" if touch else "X", "按住扫过脚前。碰到低物，先停再绕。"])
	lines.append(["摸探" if touch else "C", "按住沿墙或扶栏走。松开后再加速。"])
	if all or life or id in [8, 9, 10]:
		lines.append(["互动" if touch else "E", "靠近并面向目标，摸读、交接或问人。"])
	if all or life or id == 10:
		lines.append([("更多 · 聆听" if id == 21 else "聆听") if touch else "Q", "停下脚步，按住并转头，分辨声音。"])
	if all or life:
		lines.append(["更多 · 回想" if touch else "F", "回想手上的事和摸过的地标。"])
	if all or community:
		lines.append(["桥下", "沿扶手摸到圆凸点，转向它点互动，听另一端的铃声。" if touch else "按住 C 沿扶手找圆凸点，转向它按 E 听铃。"])
		if all or id in [14, 15, 16, 17]:
			lines.append(["公园牌", "摸读公园牌，听长椅旁的声标。"])
		lines.append(["更多 · 护身" if touch else "B", "社区里按住抬臂，慢慢试探上方障碍。"])
		lines.append(["更多 · 定位" if touch else "V", "被推偏或遇到封路时，先整理线索，再次确认。" + ("点「暂放」取消。" if touch else "Shift + V 暂放。")])
	if all or id == 12 or market or id in [14,16]:
		lines.append(["更多 · 清单", "按住从左往右滑过两行，点「收起」换回盲杖。"] if touch else ["G", "换清单或盲杖。右键开合，按住左键逐行摸读。"])
	if all or market:
		lines.append(["更多 · 收袋" if touch else "H", "把购物袋放进背包，腾手护身。再按取出。"])
	if not touch:
		lines.append(["Tab", "翻开记录。用上下键翻看，按 Tab 收起。"])
		lines.append(["Esc", "暂停。M 选中返回主菜单，回车确认。"])
		lines.append(["F11", "切换全屏和窗口。"])
	return lines
