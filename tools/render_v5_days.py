"""和游戏一样，以同一张社区图为底，只叠加当天的局部变化。"""
import json
from pathlib import Path
from render_v4_neighborhood_map import DATA, ROOT, render


def build_day(key, row, layers):
    data = json.loads(DATA.read_text(encoding="utf-8"))
    data.update(row, version="1.0")
    data["spawn"] = row.get("spawn", data["spawn"])
    for name in row.get("layers", []):
        for group, entries in layers[name].items():
            if group == "noise":
                for zone in data["regions"]:
                    zone["noise"] = entries.get(zone["id"], zone["noise"])
            else:
                data.setdefault(group, []).extend(entries)
    data["points"] = [p for p in data["points"] if p["id"] not in row.get("hidden_points", [])
                      and ("active_points" not in row or p["id"] in row["active_points"])]
    if not row["works"]:
        data["points"] = [p for p in data["points"] if p["id"] != "works_notice"]
        data["roadworks"]["closed_path"] = []
    if not row["guide"]:
        data["npcs"] = [n for n in data["npcs"] if n["id"] != "courtyard_local"]
    output = ROOT / "docs" / "maps" / (key + ".svg")
    output.parent.mkdir(exist_ok=True)
    output.write_text(render(data), encoding="utf-8")


if __name__ == "__main__":
    config = json.loads((ROOT / "data/community_days.json").read_text(encoding="utf-8"))
    for key, row in config["days"].items():
        build_day(key, row, config["layers"])
