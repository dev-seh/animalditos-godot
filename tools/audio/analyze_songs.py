"""Mapa de energia de cada tema: lo que el juego usa para seguir la cancion compas por compas.

    python tools/audio/analyze_songs.py

Lee data/tracks.json + los .ogg y escribe data/song_map.json:
  bars  = energia 0..1 de cada compas (volumen + graves, relativa al propio tema)
  drops = compases donde el tema "entra" (sube de golpe); el mundo pega un sacudon ahi
Volver a correrlo si cambian los masters, los bpm o los beat_offset.
"""
import json
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np
import soundfile as sf

ROOT = Path(__file__).resolve().parents[2]
MIN_DROP_GAP = 8  # compases entre drops


def analyze(track):
    path = ROOT / track["file"].removeprefix("res://")
    data, sr = sf.read(path, dtype="float32", always_2d=True)
    mono = data.mean(axis=1)
    bar = 4 * 60.0 / track["bpm"]
    n = int((len(mono) / sr - track["beat_offset"]) / bar) + 1
    loud, low = [], []
    for i in range(n):
        a = int((track["beat_offset"] + i * bar) * sr)
        seg = mono[a:a + int(bar * sr)]
        if len(seg) < sr // 4:
            loud.append(0.0), low.append(0.0)
            continue
        loud.append(float(np.sqrt(np.mean(seg ** 2))))
        spec = np.abs(np.fft.rfft(seg)) ** 2
        freqs = np.fft.rfftfreq(len(seg), 1 / sr)
        low.append(float(np.sqrt(spec[(freqs > 30) & (freqs < 160)].sum()) / len(seg)))

    def norm(x):
        x = np.array(x)
        lo, hi = np.percentile(x, 4), np.percentile(x, 92)
        return np.clip((x - lo) / max(hi - lo, 1e-9), 0, 1)

    e = 0.55 * norm(loud) + 0.45 * norm(low)
    rises = []
    for i in range(2, n - 1):
        before = e[max(0, i - 2):i].mean()
        after = e[i:i + 2].mean()
        rises.append((after - before, i))
    drops = []
    for gain, i in sorted(rises, reverse=True):
        if gain < 0.22 or len(drops) >= 6:
            break
        if all(abs(i - d) >= MIN_DROP_GAP for d in drops):
            drops.append(i)
    return {"number": track["number"], "bars": [round(float(v), 2) for v in e], "drops": sorted(drops)}


def main():
    tracks = json.loads((ROOT / "data/tracks.json").read_text(encoding="utf8"))["tracks"]
    with ProcessPoolExecutor(max_workers=3) as ex:
        songs = list(ex.map(analyze, tracks))
    lines = ",\n".join("    " + json.dumps(s, separators=(",", ":")) for s in songs)
    (ROOT / "data/song_map.json").write_text(
        '{\n  "_nota": "Generado por tools/audio/analyze_songs.py. No editar a mano.",\n  "songs": [\n%s\n  ]\n}\n' % lines,
        encoding="utf8", newline="\n")
    for s in songs:
        blocks = "".join(" .:-=+*#%@"[min(int(v * 10), 9)] for v in s["bars"])
        print("%2d %3d compases drops=%s\n   |%s|" % (s["number"], len(s["bars"]), s["drops"], blocks))


if __name__ == "__main__":
    main()
