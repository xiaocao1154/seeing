"""在项目根目录运行，输出四段短音。用 sound-studio 的 ui 预设做母带。"""
import json
import math
import struct
import wave
from pathlib import Path

rate = 48000
out = Path(".godot/raw")
out.mkdir(parents=True, exist_ok=True)
for spec in json.loads(Path("docs/pixel_ui_sounds.json").read_text(encoding="utf-8"))["items"]:
    options = spec["params"]
    note = options["note"]
    notes = [note]
    length = options.get("seconds", .068)
    if spec["recipe"] == "toggle":
        notes.append(note + 5)
        if not options["on"]:
            notes.reverse()
    if spec["recipe"] == "pop":
        length = options["decay"] * 4
    samples = []
    for pitch in notes:
        frequency = 440 * 2 ** ((pitch - 69) / 12)
        phase = 0
        for frame in range(round(length * rate)):
            t = frame / rate
            sweep = 1 + 0.45 * math.exp(-t * 125) if spec["recipe"] == "pop" else 1
            phase += math.tau * frequency * sweep / rate
            env = min(1, t / .003, (length - t) / .012) * math.exp(-t * 3 / length)
            tone = math.sin(phase) + .09 * math.sin(phase * 3) + .025 * math.sin(phase * 5)
            samples.append(round(tone * env * 21500))
    with wave.open(str(out / (spec["name"] + ".wav")), "wb") as target:
        target.setparams((1, 2, rate, 0, "NONE", ""))
        target.writeframes(struct.pack("<%dh" % len(samples), *samples))
