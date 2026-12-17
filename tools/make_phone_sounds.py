"""Synthesises the emergency phone's three sounds (no paid generation) and registers them.

    python -I tools/make_phone_sounds.py

Writes assets/audio/sfx/phone_key.ogg (a DTMF-like beep), phone_ring.ogg (the German ring-back
tone: 425 Hz, 1 s on, 4 s off) and phone_pickup.ogg (a click), and adds their entries to
assets/audio/sounds.json and assets/audio/generated.json (origin "synthesised").
Needs numpy and ffmpeg on the PATH.
"""

from __future__ import annotations

import datetime
import json
import shutil
import subprocess
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
AUDIO = ROOT / "assets" / "audio"
RATE = 44100


def tone(freqs: list[float], seconds: float) -> np.ndarray:
    t = np.arange(int(seconds * RATE)) / RATE
    return sum(np.sin(2 * np.pi * f * t) for f in freqs) / len(freqs)


def fade(x: np.ndarray, in_s: float, out_s: float) -> np.ndarray:
    x = x.copy()
    n_in, n_out = int(in_s * RATE), int(out_s * RATE)
    x[:n_in] *= np.linspace(0, 1, n_in)
    x[len(x) - n_out:] *= np.linspace(1, 0, n_out)
    return x


def key() -> np.ndarray:
    return fade(tone([697, 1209], 0.12), 0.005, 0.02) * 0.5  # the DTMF pair of the digit 1


def ring() -> np.ndarray:
    on = fade(tone([425], 1.0), 0.02, 0.02) * 0.4
    return np.concatenate([on, np.zeros(4 * RATE)])  # 1 s on, 4 s off


def pickup() -> np.ndarray:
    n = int(0.05 * RATE)
    noise = np.random.default_rng(7).standard_normal(n) * np.exp(-np.arange(n) / (0.008 * RATE))
    return noise / np.abs(noise).max() * 0.5


SOUNDS = [
    ("phone_key", key, False, "a key of the emergency phone is pressed", "DTMF-like keypad beep, 0.12 s (synthesised)"),
    ("phone_ring", ring, False, "the emergency phone rings while a call is put through", "German ring-back tone, 425 Hz, 1 s on and 4 s off (synthesised)"),
    ("phone_pickup", pickup, False, "the dispatcher picks up", "Short handset click, 0.05 s (synthesised)"),
]


def encode(mono: np.ndarray, path: Path) -> None:
    ffmpeg = shutil.which("ffmpeg")
    if not ffmpeg:
        sys.exit("ffmpeg is not on the PATH")
    stereo = np.repeat(mono[:, None], 2, axis=1).astype(np.float32)
    path.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run([ffmpeg, "-v", "error", "-y", "-f", "f32le", "-ac", "2", "-ar", str(RATE), "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "5", str(path)], input=stereo.tobytes(), check=True)


def register(manifest: Path, entry: dict) -> None:
    """Adds the entry to sounds.json as a line of its own, as the others are (unless it is there)."""
    text = manifest.read_text(encoding="utf-8")
    if f'"key": "{entry["key"]}"' in text:
        return
    end = text.rindex("\n  ]")
    line = "    " + json.dumps(entry, ensure_ascii=False)
    manifest.write_text(text[:end] + ",\n" + line + text[end:], encoding="utf-8")


def main() -> None:
    record_path = AUDIO / "generated.json"
    record = json.loads(record_path.read_text(encoding="utf-8"))
    for name, make, loop, use, prompt in SOUNDS:
        samples = make()
        encode(samples, AUDIO / "sfx" / f"{name}.ogg")
        register(AUDIO / "sounds.json", {"key": name, "kind": "sfx", "loop": loop,
                                         "duration": max(1, round(len(samples) / RATE)), "level_db": -20,
                                         "use": use, "prompt": prompt})
        record[name] = {"source": "synthesised", "file": f"{name}.ogg", "prompt": prompt,
                        "seconds": round(len(samples) / RATE, 2), "loop": loop,
                        "made": datetime.date.today().isoformat()}
        print(f"  saved {name}.ogg ({len(samples) / RATE:.2f} s)")
    record_path.write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
