"""Convierte los masters de ERROR 404 a OGG para el juego y detecta BPM + fase del primer beat.

Uso:  python tools/audio/import_songs.py "F:/ANIMALDITOS/NUEVAS MEZCLAS 2026-2027/ERROR 404/MASTERS"
Salida: assets/music/NN_slug.ogg  +  data/tracks.json (orden de niveles = orden de ORDER).

El BPM detectado puede salir al doble o a la mitad: si un tema se siente raro, corregí "bpm"
en data/tracks.json (y opcionalmente "beat_offset", en segundos) sin volver a correr esto.
Con --only-analyze no reescribe los .ogg.
"""
import json
import re
import sys
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy.signal import resample_poly

ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / "assets" / "music"
DATA = ROOT / "data" / "tracks.json"

# Orden de los niveles = orden del disco ERROR 404 (prefijo del nombre del archivo -> título en el juego).
# Lado A: 1-9, interludio: 10, Lado B: 11-19. Reordenar acá o en data/tracks.json.
ORDER = [
    ("TEMPORADA DE CAZA", "Temporada de Caza"),
    ("N.D.S.", "N.D.S."),
    ("Galletita", "Galletita Tropicana"),
    ("154", "¿Qué está bien qué está mal?"),
    ("Postdata", "Postdata (con Yordu)"),
    ("antivirulana", "Antivirulana"),
    ("DR PEPA", "Dr. Pepa"),
    ("Alto rancio", "Alto Rancio"),
    ("GLORIA", "Gloria"),
    ("PIU AVANTI", "Piú Avanti"),
    ("MODO ZEN", "Modo Zen-cillo"),
    ("LA COSA VERDE SECA", "La Cosa Verde Seca"),
    ("EL QUE ADIVINA", "El que Adivina"),
    ("ALHAJAS", "Alhajas"),
    ("EL VELON", "El Velón"),
    ("1MG", "1MG"),
    ("Inspector Cobani", "Inspector Cobani"),
    ("19 - Lowrider", "Lowrider"),
    ("EL TIEMPO PASA", "El Tiempo Pasa"),
]

SR_A = 11025      # frecuencia de análisis
HOP = 128         # ~11.6 ms por frame
NFFT = 1024


def slug(s: str) -> str:
    s = s.lower()
    for a, b in (("á", "a"), ("é", "e"), ("í", "i"), ("ó", "o"), ("ú", "u"), ("ñ", "n")):
        s = s.replace(a, b)
    return re.sub(r"[^a-z0-9]+", "_", s).strip("_")


def onset_envelope(mono: np.ndarray) -> np.ndarray:
    n = 1 + (len(mono) - NFFT) // HOP
    idx = np.arange(NFFT)[None, :] + HOP * np.arange(n)[:, None]
    frames = mono[idx] * np.hanning(NFFT)[None, :]
    mag = np.abs(np.fft.rfft(frames, axis=1))
    logm = np.log1p(100.0 * mag)
    flux = np.maximum(logm[1:] - logm[:-1], 0.0)
    # graves pesan más (bombo) pero sin ignorar el redoblante
    freqs = np.fft.rfftfreq(NFFT, 1.0 / SR_A)
    w = np.where(freqs < 200, 2.0, 1.0)
    env = (flux * w[None, :]).sum(axis=1)
    env = np.concatenate([[0.0], env])
    env -= np.convolve(env, np.ones(32) / 32, mode="same")  # sacar la tendencia lenta
    env = np.maximum(env, 0.0)
    return env / (env.max() + 1e-9)


def detect_tempo(env: np.ndarray) -> tuple[float, float]:
    fps = SR_A / HOP
    # 1) autocorrelación -> período aproximado, con preferencia alrededor de 95 BPM
    e = env - env.mean()
    ac = np.correlate(e, e, mode="full")[len(e) - 1:]
    best_bpm, best_score = 90.0, -1e9
    for bpm in np.arange(60.0, 180.0, 0.25):
        lag = fps * 60.0 / bpm
        i = int(lag)
        v = ac[i] + (ac[i + 1] - ac[i]) * (lag - i)
        prior = np.exp(-0.5 * (np.log2(bpm / 95.0) / 0.6) ** 2)
        if v * prior > best_score:
            best_score, best_bpm = v * prior, bpm
    # 2) búsqueda fina de período y fase sobre todo el tema (tempo constante de DAW)
    t = np.arange(len(env)) / fps
    duration = t[-1]
    best = (best_score, best_bpm, 0.0)
    best_score = -1.0
    for bpm in np.arange(best_bpm * 0.985, best_bpm * 1.015, 0.01):
        period = 60.0 / bpm
        beats = np.arange(0.0, duration - period, period)
        for phase in np.arange(0.0, period, 0.005):
            fi = (beats + phase) * fps
            s = np.interp(fi, np.arange(len(env)), env).sum()
            if s > best_score:
                best_score, best = s, (s, bpm, phase)
    return round(float(best[1]), 2), round(float(best[2]), 3)


def main() -> None:
    src = Path(sys.argv[1])
    only_analyze = "--only-analyze" in sys.argv
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    DATA.parent.mkdir(parents=True, exist_ok=True)
    wavs = sorted(src.glob("*.wav"))
    tracks = []
    for n, (prefix, title) in enumerate(ORDER, start=1):
        match = [w for w in wavs if w.name.startswith(prefix)]
        if not match:
            print("FALTA", prefix)
            continue
        wav = match[0]
        audio, sr = sf.read(str(wav), dtype="float32", always_2d=True)
        duration = len(audio) / sr
        mono = audio.mean(axis=1)
        mono = resample_poly(mono, SR_A, sr).astype(np.float32)
        bpm, offset = detect_tempo(onset_envelope(mono))
        name = "%02d_%s.ogg" % (n, slug(title))
        if not only_analyze:
            # por bloques: libsndfile se cuelga escribiendo Vorbis de un solo tirón
            with sf.SoundFile(str(OUT_DIR / name), "w", sr, audio.shape[1], format="OGG", subtype="VORBIS",
                              compression_level=0.45) as f:
                for i in range(0, len(audio), 32768):
                    f.write(audio[i:i + 32768])
        tracks.append({
            "number": n, "title": title, "file": "res://assets/music/" + name,
            "source": wav.name, "duration": round(duration, 2), "bpm": bpm, "beat_offset": offset,
        })
        print("%02d %-24s %6.1fs  %6.2f BPM  offset %.3f" % (n, title, duration, bpm, offset), flush=True)
    DATA.write_text(json.dumps({"album": "ERROR 404", "tracks": tracks}, indent=2, ensure_ascii=False), encoding="utf-8")
    print("->", DATA)


if __name__ == "__main__":
    main()
