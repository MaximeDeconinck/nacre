"""Cuts the takes of filme.py into the clips of the landing page: only the
beginning and the end go, nothing in between.

    python3 scripts/monte.py DIR TAKE:SCENE[+SCENE…][*N] …     makes site/demos/<scene>.mp4 and .jpg
(the answer) and -debut.jpg (the first frame)

*N: the wait of the first scene, between the request and the answer, goes N
times faster. The page says so on the clip.
"""
import json, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

DIR, OUT = Path(sys.argv[1]), Path(__file__).resolve().parent.parent / "site/demos"
OUT.mkdir(exist_ok=True)
# A request that waits for the person never ends: its clip does.
MOST = 10
CROP = "crop=2080:1484:60:0"


def cut(job):
    (take, scenes), fast = job.split("*")[0].split(":"), int(job.split("*")[1]) if "*" in job else 1
    times = {x["scene"]: x for x in json.loads((DIR / f"{take}.json").read_text(encoding="utf-8"))}
    names = scenes.split("+")
    first, last = times[names[0]], times[names[-1]]
    waits = "in front" not in last["says"] or " 14.0 s" in last["says"] or "Appuie sur" in last["says"]
    ended = min(last["answered"], last["at"] + MOST) if waits else last["answered"]
    start, end = first["at"] - 0.2, min(last["end"], ended + 4.5)
    seconds, speed = end - start, []
    if fast > 1:
        # Spoken, thought about, answered.
        a, b = first["at"] + 4.2 - start, first["answered"] - 0.6 - start
        speed = ["-filter_complex", f"[0:v]fps=30,split=3[x][y][z];[x]trim=0:{a:.2f},setpts=PTS-STARTPTS[p];[y]trim={a:.2f}:{b:.2f},setpts=(PTS-STARTPTS)/{fast}[q];[z]trim={b:.2f}:{seconds:.2f},setpts=PTS-STARTPTS[r];[p][q][r]concat=n=3,{CROP},scale=1560:-2:flags=lanczos,fps=30"]
        seconds = a + (b - a) / fast + seconds - b
    ff = ["nice", "ffmpeg", "-v", "error", "-y", "-threads", "3"]
    movie = OUT / f"{names[0]}.mp4"
    subprocess.run(ff + ["-ss", f"{start:.2f}", "-i", DIR / f"{take}.mp4", *([] if speed else ["-t", f"{seconds:.2f}"]), "-an", *(speed or ["-vf", f"{CROP},scale=1560:-2:flags=lanczos,fps=30"]),
                         "-c:v", "libx264", "-preset", "slow", "-crf", "25", "-pix_fmt", "yuv420p", "-movflags", "+faststart", "-map_metadata", "-1", movie], check=True)
    subprocess.run(ff + ["-ss", f"{ended + 0.8:.2f}", "-i", DIR / f"{take}.mp4", "-frames:v", "1", "-vf", f"{CROP},scale=1040:-2", "-q:v", "4", OUT / f"{names[0]}.jpg"], check=True)
    # What is on the screen before the first frame of the clip has come.
    subprocess.run(ff + ["-ss", f"{start + 0.05:.2f}", "-i", DIR / f"{take}.mp4", "-frames:v", "1", "-vf", f"{CROP},scale=1040:-2", "-q:v", "4", OUT / f"{names[0]}-debut.jpg"], check=True)
    return f"{names[0]}: {seconds:.1f} s, {movie.stat().st_size // 1024} Ko"


with ThreadPoolExecutor(2) as pool:
    for line in pool.map(cut, sys.argv[2:]): print(line)
