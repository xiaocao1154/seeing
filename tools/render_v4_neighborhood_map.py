"""使用游戏的地图配置重新生成 V4 社区平面图。"""

import json
from html import escape
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "data" / "v4_neighborhood.json"
OUTPUT = ROOT / "docs" / "v4_neighborhood_map.svg"
ORIGIN_X, ORIGIN_Y, SCALE = 64, 113, 6.38
INK, MUTED, PAPER = "#1b2832", "#475b62", "#f5f1e7"
MAIN, ALTERNATE, GOLD = "#a74c30", "#42658b", "#ad8236"
WALKER, TRAFFIC, SOUND = "#39745e", "#9e4637", "#537b87"
WORKS = "#b56337"


def xy(position):
    x, z = position
    return ORIGIN_X + x * SCALE, ORIGIN_Y + z * SCALE


def rect(x, y, w, h, style):
    return f'<rect x="{x:.2f}" y="{y:.2f}" width="{w:.2f}" height="{h:.2f}" {style}/>'


def box(bounds, style):
    x, y = xy(bounds[:2])
    right, bottom = xy(bounds[2:])
    return rect(x, y, right - x, bottom - y, style)


def line(points, style, world=True):
    if world:
        points = [xy(point) for point in points]
    path = " ".join(f"{x:.2f},{y:.2f}" for x, y in points)
    return f'<polyline points="{path}" fill="none" {style}/>'


def label(value, x, y, size, color=INK, bold=False, anchor="start"):
    return (f'<text x="{x:.2f}" y="{y:.2f}" font-size="{size}" text-anchor="{anchor}" '
            f'font-weight="{700 if bold else 400}" fill="{color}">{escape(str(value))}</text>')


def circle(position, radius, style):
    x, y = xy(position)
    return f'<circle cx="{x:.2f}" cy="{y:.2f}" r="{radius:.2f}" {style}/>'


def doorway(bounds, door):
    x0, z0, x1, z1 = bounds
    center, half, side = door["center"], door["width"] / 2, door["side"]
    if side in ("e", "w"):
        x = x0 if side == "w" else x1
        return [(x, center - half), (x, center + half)]
    z = z0 if side == "n" else z1
    return [(center - half, z), (center + half, z)]


def marker(key, color):
    return (f'<marker id="{key}" markerWidth="9" markerHeight="9" refX="7" refY="4.5" '
            f'orient="auto"><path d="M1,1 L7,4.5 L1,8 Z" fill="{color}"/></marker>')


def surfaces(parts, data):
    area_colors = {
        "courtyard": "#eee5d3", "clinic_walk": "#e7e6dc", "market_walk": "#f0e0ce",
        "commerce": "#ebe0da", "park": "#c9d9be", "bus": "#d2dee2",
    }
    for region in reversed(data["regions"]):
        fill = area_colors.get(region["id"])
        if fill:
            parts.append(box(region["rect"], f'fill="{fill}" stroke="#a1a68f" stroke-width=".75"'))
    for road in data["roads"]:
        parts.append(box(road["rect"], 'fill="#809193"'))
    for start, end in [((62, 0), (62, 112)), ((0, 56), (128, 56))]:
        parts.append(line([start, end], 'stroke="#f3e7b3" stroke-width="1.2" stroke-dasharray="8 6"'))
    for x in range(0, 129, 8):
        parts.append(line([(x, 0), (x, 112)], 'stroke="#32463e" opacity=".12"'))
    for z in range(0, 113, 8):
        parts.append(line([(0, z), (128, z)], 'stroke="#32463e" opacity=".12"'))
    for zone in data["audio_zones"]:
        parts.append(circle(zone["position"], zone["range"] * SCALE, f'fill="#729da2" fill-opacity=".08" stroke="{SOUND}" '
                            'stroke-width="1.25" stroke-dasharray="5 5" opacity=".76"'))
    for crossing in data["crossings"]:
        x, z = crossing["center"]
        width, span = crossing["width"] / 2, crossing["span"] / 2
        horizontal = crossing["axis"] == "x"
        bounds = ((x - span, z - width, x + span, z + width) if horizontal
                  else (x - width, z - span, x + width, z + span))
        parts.append(box(bounds, 'fill="#b2bfc0" stroke="#344f53" stroke-width=".7"'))
        for tick in range(-5, 6):
            stripe = ([(x + tick, z - width + .25), (x + tick, z + width - .25)] if horizontal
                      else [(x - width + .25, z + tick), (x + width - .25, z + tick)])
            parts.append(line(stripe, 'stroke="#edf0df" stroke-width="2.4"'))
    for building in data["buildings"]:
        fill = "#d0d6d3" if building["interior"] else "#9faaa9"
        parts.append(box(building["rect"], f'fill="{fill}" stroke="#34474e" stroke-width="2.4"'))
        entrances = building.get("doors", [building["door"]] if "door" in building else [])
        for door in entrances:
            parts.append(line(doorway(building["rect"], door), 'stroke="#f6f2e8" stroke-width="4.2"'))


def marker_layers(parts, data):
    works = data["roadworks"]
    bypass = next(route for route in data["routes"] if route["id"] == "works_bypass")
    task = data.get("task", "clinic")
    paths = {p["id"]: p["points"] for p in data["tactile_paths"]}
    if task in ("saturday", "clinic"):
        parts.append(line(data["routes"][0]["points"], f'stroke="{MAIN}" stroke-width="6" stroke-dasharray="5 7" opacity=".8"'))
    if task == "clinic":
        parts.append(line(data["routes"][1]["points"], f'stroke="{ALTERNATE}" stroke-width="6" stroke-dasharray="5 7" opacity=".8"'))
    elif task in ("saturday", "shopping"):
        parts.append(line(paths["home_exit"][:3] + paths["west_market"], f'stroke="{MAIN}" stroke-width="6" stroke-dasharray="5 7" opacity=".8"'))
        parts.append(line(paths["quiet_market"], f'stroke="{ALTERNATE}" stroke-width="6" stroke-dasharray="5 7" opacity=".8"'))
    elif task == "sunday":
        parts.append(line([data["spawn"], paths["property"][-1]], f'stroke="{MAIN}" stroke-width="6" stroke-dasharray="5 7"'))
        parts.append(line(paths["tea_cross"], f'stroke="{ALTERNATE}" stroke-width="6" stroke-dasharray="5 7"'))
    elif task == "delivery" and not data["works"]:
        parts.append(line(paths["repaired_lane"], f'stroke="{MAIN}" stroke-width="6" stroke-dasharray="5 7"'))
    if data.get("works", True):
        parts.append(line(bypass["points"], 'stroke="#74538a" stroke-width="5" stroke-dasharray="7 4"'))
        parts.append(line(works["closed_path"], f'stroke="{WORKS}" stroke-width="2" stroke-dasharray="2 4"'))
    for edge in works["channel_edges"]:
        parts.append(box(edge, 'fill="#596367"'))
    if data.get("works", True):
        parts.append(box(works["barrier_rect"], f'fill="{WORKS}" stroke="#773e25"'))
    for obj in data.get("upper_obstacles", []):
        x, z = obj["position"]
        width, _, depth = obj["size"]
        parts.append(box([x-width/2, z-depth/2, x+width/2, z+depth/2], 'fill="#94393d" stroke="#94393d"'))
    if "underpass" in data:
        bridge = data["underpass"]
        left, top, right, bottom = bridge["rect"]
        mid = (top + bottom) / 2
        for x in bridge["piers"]:
            parts.append(box([x-.6, mid-.55, x+.6, mid+.55], 'fill="#455454"'))
        for z in (mid-4, mid+4):
            parts.append(line([[0,z],[128,z]], 'stroke="#506964" stroke-width="1.5" stroke-dasharray="8 6"'))
        parts.append(box(bridge["rect"], 'fill="#ffe6ad" stroke="#754426" stroke-width="1.8"'))
        parts.append(box([left, bridge["covered"][0], right, bridge["covered"][1]], 'fill="#c9966c"'))
        x, y = xy([left - 11, mid + 1])
        parts.append(label("桥下地道", x, y, 14, bold=True))
    for path in data["tactile_paths"]:
        parts.append(line(path["points"], f'stroke="{GOLD}" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"'))
    for group, tint, dash in [("npcs", WALKER, "4 3"), ("vehicles", TRAFFIC, "8 4")]:
        for item in data[group]:
            parts.append(line([item["from"], item["to"]], f'stroke="{tint}" stroke-width="2.2" '
                              f'stroke-dasharray="{dash}" marker-end="url(#{group})"'))
    for item in data["props"]:
        x, y = xy(item["position"])
        if item["kind"] == "tree":
            parts.append(circle(item["position"], 7, 'fill="#7e9a73" stroke="#456f52" stroke-width="1.3"'))
            parts.append(circle(item["position"], 2, 'fill="#456f52"'))
        else:
            color = "#b06a41" if item["kind"] == "barrier" else "#506964"
            parts.append(rect(x - 3.4, y - 2.7, 6.8, 5.4, f'rx="1" fill="{color}"'))
    for item in data["landmarks"]:
        x, y = xy(item["position"])
        parts.append(f'<path d="M {x:.2f} {y-4:.2f} l4 4 -4 4 -4 -4 z" fill="#805b24" stroke="#fff3ce" stroke-width="1.1"/>')
    for index, item in enumerate(data["points"], 1):
        x, y = xy(item["position"])
        parts.append(circle(item["position"], 7.3, 'fill="#1e3c46" stroke="#f5f1e7" stroke-width="1.2"'))
        parts.append(label(f"{index:02d}", x, y + 3, 8.7, "white", anchor="middle"))
    parts.append(circle(data["spawn"], 5.6, 'fill="#bc6041" stroke="white" stroke-width="1.5"'))
    for name, position, size in [
        ("住宅一楼", (8.3, 8.9), 13), ("小区内院", (35, 8), 16), ("物业厅", (32, 43.3), 12),
        ("健康中心", (85, 17), 16), ("室内连廊", (89, 26.9), 12), ("洗手间", (114, 11.8), 12),
        ("社区公园", (113, 31.3), 16), ("十字口", (57.3, 52.5), 11), ("公交站", (100.5, 64.8), 14),
        ("南街商业", (79, 100.6), 16), ("杂货店", (78.8, 82.8), 14), ("菜市场", (11.5, 78.5), 16),
        ("静侧入口", (1.8, 91.5), 12), ("市场外街", (31, 66.7), 14),
    ]:
        x, y = xy(position)
        parts.append(label(name, x, y, size, bold=True))


def legend(parts, data):
    for x in range(0, 129, 16):
        px, py = xy((x, 0))
        parts.append(label(x, px, py - 8, 11, MUTED, anchor="middle"))
    for z in range(0, 113, 16):
        px, py = xy((0, z))
        parts.append(label(z, px - 12, py + 4, 11, MUTED, anchor="end"))
    right = 914
    parts.append(label("N", 1195, 75, 17, bold=True, anchor="middle"))
    parts.append('<path d="M1195,29 l-7,22 7,-5 7,5z" fill="#243a42"/>')
    parts.append(label("场景与可达性", right, 137, 24, bold=True))
    for index, (name, color, dash) in enumerate([
        ("任务路径", MAIN, "5 6"), ("分岔或绕行", ALTERNATE, "5 6"), ("连续盲道", GOLD, ""),
        ("NPC 往返", WALKER, "4 3"), ("车辆行驶", TRAFFIC, "8 4"), ("声源最大范围", SOUND, "5 4"),
    ]):
        y = 169 + index * 25
        parts.append(line([(right, y - 4), (right + 44, y - 4)],
                          f'stroke="{color}" stroke-width="3" stroke-dasharray="{dash}"', False))
        parts.append(label(name, right + 57, y, 15, MUTED))
    parts.append(label("◆ 触觉地标　●06 交互点", right, 322, 14, MUTED))
    parts.append(label("浅灰：可进建筑　深灰：不可进", right, 345, 14, MUTED))
    parts.append(label("棕色封栏　紫色绕行　红色高障碍", right, 368, 14, MUTED))
    parts.append(label("交互与设施", right, 409, 23, bold=True))
    for index, item in enumerate(data["points"], 1):
        x, z = item["position"]
        y = 433 + (index - 1) * min(19, 393 / max(len(data["points"]) - 1, 1))
        parts.append(label(f"{index:02d}  {item['label']}", right, y, 14, MUTED))
        parts.append(label(f"({x:g}, {z:g})", 1210, y, 13, MUTED, anchor="end"))
    parts.append(label("环境声强参考（0 静 · 1 最嘈杂）", right, 844, 14, bold=True))
    parts.append(label("住宅 .13　公园 .16　健康中心 .19", right, 866, 14, MUTED))
    market = next(zone["noise"] for zone in data["regions"] if zone["id"] == "market_hall")
    parts.append(label(f"公交 .60　主街 .76　市场 {market:.2f}", right, 888, 14, MUTED))
    parts.append(line([(64, 870), (166.08, 870)], 'stroke="#263e43" stroke-width="2.4"', False))
    for x, text in [(64, "0"), (115.04, "8"), (166.08, "16 m")]:
        parts.append(line([(x, 866), (x, 874)], 'stroke="#263e43" stroke-width="1.6"', False))
        parts.append(label(text, x, 891, 12, MUTED, anchor="middle"))
    parts.append(label("每格 8 m · X 向东 · Z 向南 · 128 × 112 m", 229, 875, 15, MUTED))
    parts.append(label("v4_neighborhood.json + community_days.json" if "task" in data else "来源　tla/data/v4_neighborhood.json", right, 910, 12, MUTED))


def render(data):
    parts = [
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1250 925" role="img" '
        'aria-labelledby="map-title map-desc" font-family="Microsoft YaHei, Noto Sans CJK SC, sans-serif">',
        '<title id="map-title">《盲》社区总平面图</title>',
        '<desc id="map-desc">每格八米，住宅在西北，健康中心与公园在东北，市场在西南，商街及公交在东南。四条横道连接各区，物业北巷可沿盲道绕过封栏。</desc>',
        '<defs><clipPath id="site">', box(data["bounds"], ""), '</clipPath>',
        marker("npcs", WALKER), marker("vehicles", TRAFFIC), '</defs>',
        rect(0, 0, 1250, 925, f'fill="{PAPER}"'),
        label("《盲》 " + data.get("version", "V4.1"), 63, 57, 39, bold=True),
        label(data.get("label", "平凡的一天") + " · 社区总平面", 306, 57, 27, bold=True),
        label("住宅、市场、公交、公园与健康中心的连续空间", 65, 85, 16, MUTED),
        '<g clip-path="url(#site)">', box(data["bounds"], 'fill="#e8e2d4"'),
    ]
    surfaces(parts, data)
    marker_layers(parts, data)
    parts.extend(['</g>', box(data["bounds"], 'fill="none" stroke="#283f46" stroke-width="2"')])
    legend(parts, data)
    parts.append("</svg>")
    return "\n".join(parts) + "\n"


if __name__ == "__main__":
    OUTPUT.write_text(render(json.loads(DATA.read_text(encoding="utf-8"))), encoding="utf-8")
