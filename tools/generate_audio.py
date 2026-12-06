"""Makes the game's sounds and music from assets/audio/sounds.json.

Each entry in sounds.json has a key, a kind (sfx or music), a prompt, a length, whether it loops
and how loud it should sit in the game. This tool gets the audio for it and saves it as
assets/audio/<kind>/<key>.ogg, where the game picks it up (scripts/game/sounds.gd):

    python tools/generate_audio.py list
        what is there and what is missing

    python tools/generate_audio.py generate [key ...] [--force] [--dry-run]
        asks the Higgsfield API for every missing sound (or the keys given; --force makes them
        again). Needs your API key from https://console.higgsfield.ai in the environment:
            $env:HF_KEY = "<key id>:<key secret>"        (PowerShell)
        or HF_API_KEY_ID and HF_API_KEY_SECRET. Every request uses credits; --dry-run only
        shows what would be asked.

    python tools/generate_audio.py import [folder]
        takes files you made and downloaded yourself (on higgsfield.ai, or anywhere), named
        <key>.mp3 / .wav / .ogg / .flac / .m4a, from the folder (default assets/audio/incoming).

Either way the file is cleaned up the same: silence trimmed, a loop's end cross-faded into its
start so it repeats without a click, one-shots faded in and out, the level set to level_db
(RMS, dBFS) with peaks kept under -1 dBFS, then saved as Ogg Vorbis. assets/audio/generated.json
records where each file came from (model, prompt, date), for the licence notes.

Needs ffmpeg on the PATH, numpy and requests. Higgsfield's API docs only document image and
video models; the audio model paths in sounds.json are a best guess, so a failed request prints
the API's answer: put the path your API console shows in sounds.json's models.<kind>.path.
"""

from __future__ import annotations

import argparse
import datetime
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import uuid
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
AUDIO = ROOT / "assets" / "audio"
MANIFEST = AUDIO / "sounds.json"
RECORD = AUDIO / "generated.json"
API = "https://api.higgsfield.ai"
RATE = 44100
EXTENSIONS = (".ogg", ".mp3", ".wav", ".flac", ".m4a", ".opus")
PEAK_DB = -1.0
POLL_LIMIT_S = 15 * 60


# ------------------------------------------------------------------ the list


def load_manifest(path: Path = MANIFEST) -> dict:
    data = json.loads(path.read_text(encoding="utf-8"))
    keys = [s["key"] for s in data["sounds"]]
    if len(keys) != len(set(keys)):
        sys.exit("sounds.json: a key is used twice")
    for s in data["sounds"]:
        if s["kind"] not in data["models"]:
            sys.exit(f"sounds.json: {s['key']} has kind {s['kind']}, which has no model")
    return data


def target(sound: dict, out: Path = AUDIO) -> Path:
    return out / sound["kind"] / f"{sound['key']}.ogg"


def choose(data: dict, keys: list[str]) -> list[dict]:
    known = {s["key"]: s for s in data["sounds"]}
    unknown = [k for k in keys if k not in known]
    if unknown:
        sys.exit(f"not in sounds.json: {', '.join(unknown)}")
    return [known[k] for k in keys] if keys else list(data["sounds"])


# ------------------------------------------------------------------ Higgsfield


def credentials() -> str:
    key = os.environ.get("HF_KEY", "")
    if not key and os.environ.get("HF_API_KEY_ID") and os.environ.get("HF_API_KEY_SECRET"):
        key = f"{os.environ['HF_API_KEY_ID']}:{os.environ['HF_API_KEY_SECRET']}"
    if ":" not in key:
        sys.exit('No Higgsfield API key. Set $env:HF_KEY = "<key id>:<key secret>" '
                 "(from https://console.higgsfield.ai), or use the import command.")
    return key


def request_body(sound: dict, model: dict) -> dict:
    body = {"prompt": sound["prompt"], "duration": sound["duration"]}
    body.update(model.get("extra", {}))
    return body


def generate_one(sound: dict, model: dict, key: str, work: Path) -> Path:
    """Submits one job, waits for it and downloads the result; returns the downloaded file."""
    import requests

    headers = {"Authorization": f"Key {key}", "Content-Type": "application/json"}
    url = f"{API}/{model['path'].strip('/')}"
    reply = requests.post(url, json=request_body(sound, model),
                          headers={**headers, "Idempotency-Key": str(uuid.uuid4())}, timeout=60)
    if reply.status_code >= 400:
        raise RuntimeError(f"{url} answered {reply.status_code}: {reply.text[:400]}")
    job = reply.json()
    status_url = job.get("status_url") or f"{API}/requests/{job['request_id']}/status"
    waited, pause = 0.0, 2.0
    while True:
        time.sleep(pause)
        waited += pause
        pause = min(pause * 1.5, 15.0)
        state = requests.get(status_url, headers=headers, timeout=60).json()
        status = state.get("status")
        if status == "completed":
            break
        if status in ("failed", "nsfw", "canceled"):
            raise RuntimeError(f"the job ended {status}: {json.dumps(state)[:400]}")
        if waited > POLL_LIMIT_S:
            raise RuntimeError(f"no result after {POLL_LIMIT_S // 60} minutes; status page: {status_url}")
        print(f"    {status} ({waited:.0f} s)")
    link = (state.get("audio") or {}).get("url") or next(
        (a.get("url") for a in state.get("audios") or [] if a.get("url")), None)
    if not link:
        raise RuntimeError(f"the finished job has no audio url: {json.dumps(state)[:400]}")
    data = requests.get(link, timeout=300)
    data.raise_for_status()
    suffix = Path(link.split("?")[0]).suffix or ".mp3"
    path = work / f"{sound['key']}{suffix}"
    path.write_bytes(data.content)
    return path


# ------------------------------------------------------------------ cleaning up


def ffmpeg() -> str:
    found = shutil.which("ffmpeg")
    if not found:
        sys.exit("ffmpeg is not on the PATH (winget install Gyan.FFmpeg)")
    return found


def decode(path: Path) -> np.ndarray:
    """Any audio file as float32 stereo at 44.1 kHz, shape (frames, 2)."""
    raw = subprocess.run([ffmpeg(), "-v", "error", "-i", str(path), "-f", "f32le", "-ac", "2",
                          "-ar", str(RATE), "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).reshape(-1, 2).copy()


def encode(samples: np.ndarray, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run([ffmpeg(), "-v", "error", "-y", "-f", "f32le", "-ac", "2", "-ar", str(RATE), "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "5", str(path)],
                   input=samples.astype(np.float32).tobytes(), check=True)


def trim(x: np.ndarray, floor_db: float = -50.0) -> np.ndarray:
    level = np.abs(x).max(axis=1)
    loud = np.nonzero(level > 10 ** (floor_db / 20))[0]
    if loud.size == 0:
        raise RuntimeError("the file is silent")
    return x[loud[0]:loud[-1] + 1]


def make_loop(x: np.ndarray, fade_s: float) -> np.ndarray:
    """Cross-fades the end into the start, so the result repeats without a seam."""
    n = min(int(fade_s * RATE), len(x) // 3)
    if n < 16:
        return x
    t = np.linspace(0.0, 1.0, n, dtype=np.float32)[:, None]
    head = x[:n] * np.sin(t * np.pi / 2) + x[-n:] * np.cos(t * np.pi / 2)  # equal power
    return np.concatenate([head, x[n:-n]])


def fade_edges(x: np.ndarray, in_s: float = 0.005, out_s: float = 0.08) -> np.ndarray:
    x = x.copy()
    a = min(int(in_s * RATE), len(x) // 2)
    b = min(int(out_s * RATE), len(x) // 2)
    if a:
        x[:a] *= np.linspace(0, 1, a, dtype=np.float32)[:, None]
    if b:
        x[-b:] *= np.linspace(1, 0, b, dtype=np.float32)[:, None]
    return x


def level(x: np.ndarray, rms_db: float) -> np.ndarray:
    """Sets the RMS level, then lowers it again if a peak would pass PEAK_DB."""
    rms = float(np.sqrt(np.mean(x ** 2)))
    if rms <= 0:
        return x
    x = x * (10 ** (rms_db / 20) / rms)
    peak = float(np.abs(x).max())
    limit = 10 ** (PEAK_DB / 20)
    return x * (limit / peak) if peak > limit else x


def clean(source: Path, sound: dict) -> np.ndarray:
    x = trim(decode(source))
    if sound.get("max_s"):  # long recordings: keep the start (a loop then repeats it)
        x = x[: int(float(sound["max_s"]) * RATE)]
    if sound.get("loop"):
        x = make_loop(x, 2.0 if sound["kind"] == "music" else 0.5)
    else:
        x = fade_edges(x)
    return level(x, float(sound.get("level_db", -20)))


def save(source: Path, sound: dict, out: Path, origin: dict) -> Path:
    path = target(sound, out)
    samples = clean(source, sound)
    encode(samples, path)
    record = json.loads(RECORD.read_text(encoding="utf-8")) if RECORD.exists() and out == AUDIO else {}
    if sound.get("file"):
        origin = {**origin, "original": sound["file"]}
    record[sound["key"]] = {**origin, "prompt": sound["prompt"], "seconds": round(len(samples) / RATE, 2),
                            "loop": bool(sound.get("loop")), "made": datetime.date.today().isoformat()}
    if out == AUDIO:
        RECORD.write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8")
    print(f"  saved {path.relative_to(out.parent) if out == AUDIO else path} ({len(samples) / RATE:.1f} s)")
    return path


# ------------------------------------------------------------------ commands


def cmd_list(data: dict, out: Path) -> None:
    for s in data["sounds"]:
        mark = "ok     " if target(s, out).exists() else "missing"
        print(f"{mark} {s['kind']:5} {s['key']:12} {s['duration']:>4} s {'loop' if s.get('loop') else '    '}  {s.get('use', '')}")


def cmd_generate(data: dict, keys: list[str], force: bool, dry_run: bool, out: Path) -> int:
    todo = [s for s in choose(data, keys) if force or not target(s, out).exists()]
    if not todo:
        print("Nothing to make: every sound is there (use --force to make one again).")
        return 0
    if dry_run:
        for s in todo:
            model = data["models"][s["kind"]]
            print(f"would ask {API}/{model['path']} for {s['key']}: {json.dumps(request_body(s, model))}")
        print(f"{len(todo)} request(s); each uses Higgsfield credits.")
        return 0
    key = credentials()
    failed = 0
    with tempfile.TemporaryDirectory() as tmp:
        for s in todo:
            model = data["models"][s["kind"]]
            print(f"{s['key']}: {model['id']} ...")
            try:
                downloaded = generate_one(s, model, key, Path(tmp))
                save(downloaded, s, out, {"source": "higgsfield-api", "model": model["id"]})
            except Exception as error:  # report and go on with the next sound
                failed += 1
                print(f"  FAILED: {error}")
    print(f"{len(todo) - failed} made, {failed} failed.")
    return 1 if failed else 0


def cmd_import(data: dict, folder: Path, keys: list[str], out: Path) -> int:
    if not folder.is_dir():
        sys.exit(f"no folder {folder}: put the downloaded files there, named <key>.mp3 (or .wav, .ogg ...)")
    wanted = {s["key"]: s for s in choose(data, keys)}
    found = 0
    for file in sorted(folder.iterdir()):
        if file.suffix.lower() not in EXTENSIONS:
            continue
        sound = wanted.get(file.stem)
        if sound is None:
            print(f"  skipped {file.name}: no sound called {file.stem} in sounds.json")
            continue
        save(file, sound, out, {"source": "imported", "file": file.name})
        found += 1
    print(f"{found} imported." if found else "Nothing imported: name the files after the keys in sounds.json.")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("list")
    gen = sub.add_parser("generate")
    gen.add_argument("keys", nargs="*")
    gen.add_argument("--force", action="store_true")
    gen.add_argument("--dry-run", action="store_true")
    imp = sub.add_parser("import")
    imp.add_argument("folder", nargs="?", default=str(AUDIO / "incoming"))
    imp.add_argument("--only", nargs="*", default=[])
    for p in (sub.choices["list"], gen, imp):
        p.add_argument("--out", default=str(AUDIO), help=argparse.SUPPRESS)  # for checks: another folder
    args = parser.parse_args(argv)
    data = load_manifest()
    out = Path(args.out)
    if args.command == "list":
        cmd_list(data, out)
        return 0
    if args.command == "generate":
        return cmd_generate(data, args.keys, args.force, args.dry_run, out)
    return cmd_import(data, Path(args.folder), args.only, out)


if __name__ == "__main__":
    sys.exit(main())
