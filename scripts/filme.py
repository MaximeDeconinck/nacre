"""Films Nacre at work for the landing page: real requests, spoken by a voice
of macOS, on the example pages of site/film, at their real speed.

    python3 scripts/filme.py DIR TAKE     (one of SCENES; DIR/voix/*.wav, DIR/filme, DIR/place)

It takes the screen for a minute or two. It starts once nobody has used the Mac
for IDLE seconds, opens a window of its own, closes only that window, and makes
DIR/<take>.mp4 with DIR/<take>.json: when each request began, in seconds.
The papers (bench/french/dossier.py, scripts/papiers.py) are copied to
~/essai-survole for the time of the take: Spotlight does not look into
/private/tmp. The Finder takes show folders of it.
"""
import http.server, json, os, shutil, subprocess, sys, threading, time
from functools import partial
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DIR, TAKE = Path(sys.argv[1]).resolve(), sys.argv[2]
IDLE, PORT = float(os.environ.get("IDLE", 60)), 8427
WIDTH, HEIGHT, TOP = 1000, 700, 34
SCENES = {"boutique": [("boutique", "moins"), (None, "panier"), (None, "total"), ("recette", "recette")],
          "recette": [("recette", "recette")],
          "papiers": [("formulaire", "formulaire"), ("courrier", "bail")],
          "web": [("encyclo", "barre"), ("facture", "facture"), ("encyclo", "apprends"), ("message", "envoie")],
          "texte": [(None, "corrige")],
          "dossier": [("dossier", "dossier")], "hotels": [("hotel", "hotels")],
          "piles": [("Factures 2026", "combien"), ("Devis toiture", "devis")], "tableau": [("Factures 2026", "tableau")], "plan": [("semi", "plan")],
          "tri": [("À trier", "tri"), (None, "oui")], "finder": [("À trier", "range"), (None, "oui")]}[TAKE]
FINDER, HOME = TAKE in ("piles", "tableau", "tri", "finder"), Path.home() / "essai-survole"
# Opened once before, so that it can be filmed and shows no window of its own.
NUMBERS = "com.apple.iWork.Numbers" if TAKE in ("tableau", "plan") else None
# Asks for a picture that cannot be written: one second of rest in the trial, and no picture.
REST = "shot /nowhere/at/all.png"


def script(text):
    done = subprocess.run(["osascript", "-e", text], capture_output=True, text=True, timeout=20)
    if done.returncode: raise SystemExit(done.stderr)
    return done.stdout.strip()


def idle():
    # Nobody at a locked Mac either, but nothing can be placed or filmed there.
    if '"IOConsoleLocked" = Yes' in subprocess.run(["ioreg", "-n", "Root", "-d1"], capture_output=True, text=True).stdout: return 0
    out = subprocess.run(["ioreg", "-c", "IOHIDSystem"], capture_output=True, text=True).stdout
    return int(next(line for line in out.splitlines() if "HIDIdleTime" in line).split()[-1]) / 1e9


class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *_): pass


print("waits until nobody uses the Mac", flush=True)
while idle() < IDLE: time.sleep(1)
server = http.server.ThreadingHTTPServer(("127.0.0.1", PORT), partial(Quiet, directory=str(ROOT / "site/film")))
threading.Thread(target=server.serve_forever, daemon=True).start()
screen = int(script('tell application "Finder" to get item 3 of (get bounds of window of desktop)'))
left = (screen - WIDTH) // 2
bounds = f"{{{left}, {TOP}, {left + WIDTH}, {TOP + HEIGHT}}}"
if TAKE == "texte":
    app, bundle = "TextEdit", "com.apple.TextEdit"
    subprocess.run(["open", "-a", "TextEdit", DIR / "Lettre.rtf"], check=True)
    time.sleep(2.5)
    number = subprocess.run([DIR / "place", bundle, "Lettre", *map(str, (left, TOP, WIDTH, HEIGHT))], capture_output=True, text=True).stdout.strip()
    if not number.isdigit(): raise SystemExit(f"TextEdit: {number}")
elif not FINDER:
    app, bundle = "Safari", "com.apple.Safari"
    page = lambda name: f"http://localhost:{PORT}/{name}.html"
    script(f'tell application "Safari" to make new document with properties {{URL:"{page(SCENES[0][0])}"}}')
    time.sleep(1.5)
    for n in (2, 3, 4) if TAKE == "hotels" else ():
        script(f'tell application "Safari" to tell (first window whose URL of current tab is "{page(SCENES[0][0])}") to make new tab with properties {{URL:"{page(SCENES[0][0])}?{n}"}}')
    number = script(f'tell application "Safari"\nset w to first window whose name is not "" and URL of current tab is "{page(SCENES[0][0])}"\nset bounds of w to {bounds}\nreturn id of w\nend tell')
else:
    app, bundle = "Finder", "com.apple.finder"
    folder = HOME / SCENES[0][0]
    script(f'''tell application "Finder"
set w to make new Finder window to (POSIX file "{folder}" as alias)
set toolbar visible of w to false
set current view of w to icon view
set arrangement of icon view options of w to arranged by name
set icon size of icon view options of w to 80
set text size of icon view options of w to 13
set bounds of w to {bounds}
end tell''')
    number = script('tell application "Finder" to get id of front Finder window')
def place(*what): return subprocess.run([DIR / "place", NUMBERS, *map(str, what)], capture_output=True, text=True).stdout.strip()


if NUMBERS:
    was = place("-", "count")
    if was not in ("0", "no app"): raise SystemExit("Numbers has windows open: they are not mine to touch")
    (DIR / "Essai.csv").write_text("a,b\n1,2\n", encoding="utf-8")
    subprocess.run(["open", "-g", "-b", NUMBERS, DIR / "Essai.csv"], check=True)
    until = time.time() + 25
    while time.time() < until and not place("Essai", left, TOP, WIDTH, HEIGHT).isdigit(): time.sleep(0.5)
    time.sleep(1)
    place("Essai", "close")
    time.sleep(1)
    if place("-", "count") != "0": raise SystemExit("Numbers did not close the first table")
    script(f'tell application "{app}" to activate')
steps, log, stop, movie = DIR / f"{TAKE}.txt", DIR / f"{TAKE}.log", DIR / "stop", DIR / f"{TAKE}.mp4"
for old in (log, stop, movie): old.unlink(missing_ok=True)
lines = [f"front {bundle}"] + [REST] * 4
for _, voice in SCENES: lines += [f"say {DIR}/voix/{voice}.wav"] + [REST] * 6
steps.write_text("\n".join(lines) + "\n", encoding="utf-8")
margin = 50
trial = subprocess.Popen(["bash", str(ROOT / "scripts/essai_reel.sh"), str(steps), "0"], env={**os.environ, "SURVOLE_FILES": str(HOME), "SURVOLE_PATIENCE": "45"})
# Nacre is opened again for the trial: only then can it be filmed.
while not (log.exists() and "may look at the screen" in log.read_text(encoding="utf-8", errors="replace")):
    if trial.poll() is not None: raise SystemExit("the trial did not start")
    time.sleep(0.05)
film = subprocess.Popen([DIR / "filme", movie, stop, str(left - margin), "0", str(WIDTH + 2 * margin), str(TOP + HEIGHT + margin), bundle + (f",{NUMBERS}" if NUMBERS else ""), number], stdout=subprocess.PIPE, text=True)
began = float(film.stdout.readline().split()[1])
try:
    seen, scene, rests, times, placed = 0, -1, 0, [], False
    while trial.poll() is None:
        text = log.read_text(encoding="utf-8", errors="replace").splitlines() if log.exists() else []
        for line in text[seen:]:
            if "] " in line and " say /" in line: scene, rests = scene + 1, 0; times.append({"scene": SCENES[scene][1], "at": time.time() - began})
            if "says:" in line and times: times[-1].setdefault("answered", time.time() - began); times[-1].setdefault("says", line)
            if REST in line:
                rests += 1
                # The next page, once the answer has been on the screen for a while.
                if rests == 5 and 0 <= scene < len(SCENES) - 1:
                    times[-1]["end"] = time.time() - began
                    if SCENES[scene + 1][0] and FINDER: script(f'tell application "Finder" to set target of Finder window id {number} to (POSIX file "{HOME / SCENES[scene + 1][0]}" as alias)')
                    elif SCENES[scene + 1][0]: script(f'tell application "Safari" to set URL of current tab of window id {number} to "{page(SCENES[scene + 1][0])}"')
        seen = len(text)
        if NUMBERS and times and not placed: placed = place("Tableau", left, TOP, WIDTH, HEIGHT).isdigit()
        if any("[trial] finished" in line for line in text) and not stop.exists():
            times[-1]["end"] = time.time() - began
            stop.touch()
        time.sleep(0.03)
finally:
    stop.touch()
    film.wait(20)
    # Only the window opened above.
    if NUMBERS:
        place("Tableau", "close")
        time.sleep(1)
        # Opened by this take, and nothing left in it.
        if was == "no app" and place("-", "count") == "0": subprocess.run(["kill", subprocess.run(["pgrep", "-x", "Numbers"], capture_output=True, text=True).stdout.split()[0]])
    if TAKE == "texte": subprocess.run([DIR / "place", bundle, "Lettre", "close"])
    else: script(f'tell application "{app}" to close {"Finder window" if FINDER else "window"} id {number}')
    server.shutdown()
(DIR / f"{TAKE}.json").write_text(json.dumps(times, ensure_ascii=False, indent=1), encoding="utf-8")
print(json.dumps(times, ensure_ascii=False, indent=1))
