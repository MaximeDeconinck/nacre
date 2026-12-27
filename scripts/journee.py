"""A day at the Mac: requests as a person makes them, played by the real app in
the real apps, and judged by what came of them: the words of the answer, the
title of the window, the text on the screen, the files on the disk.

    python3 scripts/journee.py DIR [scene ...]     DIR/journee.json, DIR/journee.md
    DAY=final python3 scripts/journee.py DIR ...   the requests of bench/french/journee-final.json,
                                                   written by somebody who had not read the code;
                                                   DAY=reglage: those of an earlier one, since used for tuning

It takes the screen for a few minutes and starts once nobody has used the Mac
for IDLE seconds (60). Its papers, all made up, are copied to ~/essai-survole:
the only folder Nacre looks for files in meanwhile. It opens windows of its
own and closes only those.
"""
import http.server, json, os, re, shutil, subprocess, sys, threading, time, unicodedata
from functools import partial
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DIR = Path(sys.argv[1]).resolve()
IDLE, PORT, HOME = float(os.environ.get("IDLE", 60)), 8427, Path.home() / "essai-survole"
SAFARI, FINDER, TEXTEDIT, NUMBERS = "com.apple.Safari", "com.apple.finder", "com.apple.TextEdit", "com.apple.iWork.Numbers"
REST = "shot /nowhere/at/all.png"
page = lambda name: f"http://localhost:{PORT}/{name}.html"
LETTER = """Bonjour Paul,

Je vous remercie pour votre acceuil samedi. Les enfants on adoré le jardin et ils en parle encore.
Est-ce que vous seriez disponnible le dimanche 17 janvier pour venir déjeuné à la maison ?

A bientôt,
Camille
"""


def plain(text):
    text = unicodedata.normalize("NFD", text.lower().replace("’", "'"))
    return re.sub(r"\s+", " ", "".join(c for c in text if not unicodedata.combining(c)))


def tree(folder): return sorted(unicodedata.normalize("NFC", str(p.relative_to(folder))) for p in folder.rglob("*") if p.is_file() and not p.name.startswith("."))


SORTED = HOME / "À trier"
folders = lambda: {p.split("/")[0] for p in tree(SORTED) if "/" in p}
says, window, text = (lambda key: lambda *wanted: lambda seen: all(re.search(w, plain(seen[key])) for w in wanted))("says"), \
    (lambda *wanted: lambda seen: all(re.search(w, plain(seen["window"])) for w in wanted)), \
    (lambda *wanted: lambda seen: all(re.search(w, plain(seen["text"])) for w in wanted))
drawn = lambda shape: lambda seen: f"[{shape} " in seen["says"]
both = lambda *tests: lambda seen: all(test(seen) for test in tests)

# scene: (what to bring in front), then (request, what must come of it, "yes" when a question is to be answered)
SCENES = {
    "recette": ([(SAFARI, page("recette"))], [
        ("Ça cuit combien de temps, ce gratin ?", says(r"\b30\b")),
        ("On sera six à table, adapte les quantités", says(r"\b6 pommes de terre", r"\b300 ?g"))]),
    "encyclopedie": ([(SAFARI, page("encyclo"))], [
        ("Quelle longueur fait le lac ?", says(r"\b14\b")),
        ("Souligne le Semnoz", drawn("underline"))]),
    "facture": ([(SAFARI, page("facture"))], [
        ("La pose a coûté combien ?", says(r"\b112")),
        ("Entoure le total à payer", drawn("circle"))]),
    "courrier": ([(SAFARI, page("courrier"))], [
        ("Qu'est-ce que Sonia attend de moi ?", says(r"loyer")),
        ("C'est quoi mon loyer hors charges, dans mon bail ?", says(r"\b640\b"))]),
    "boutique": ([(SAFARI, page("boutique"))], [
        ("Mets la théière dans mon panier", text(r"panier.{0,40}\b1\b|\b1 article|\b49"))]),
    "aide": ([(SAFARI, page("formulaire"))], [
        ("Remplis cette demande avec ma dernière facture d'électricité", text(r"voltea energie", r"\b431\b", r"117,71"))]),
    "location": ([(SAFARI, page("dossier"))], [
        ("Remplis ce dossier à partir de mes documents", says(r"\b1[2-9] champs"))]),
    "hotels": ([(SAFARI, page("hotel") + f"?{n}") for n in (1, 2, 3, 4)], [
        ("Compare les hôtels que j'ai ouverts", says(r"capucins.*79", r"garonne.*94", r"quai rouge.*112", r"chartrons.*128"))]),
    "wikipedia": ([(SAFARI, page("encyclo"))], [
        ("Va sur Marie Curie sur Wikipédia", window(r"^safari \| marie curie")),
        ("Elle est née où ?", says(r"varsovie")),
        ("Entoure sa date de naissance", drawn("circle")),
        ("Résume-moi cette page", says(r"curie|physicienne", r"radio|radium|nobel")),
        ("Cherche ça sur YouTube", window(r"marie curie.*youtube")),
        ("Reviens à la page d'avant", window(r"^safari \| marie curie.*wikip"))]),
    "factures": ([(FINDER, HOME / "Factures 2026")], [
        ("L'électricité m'a coûté combien cette année ?", says(r"628,92")),
        ("Et la fibre ?", says(r"101,9[56]")),
        ("Quelle est la facture la plus chère ?", says(r"delmas|chaudiere|chauffage"))]),
    "devis": ([(FINDER, HOME / "Devis toiture")], [
        ("Lequel de ces artisans est le moins cher ?", says(r"moins cher.*loiseau|loiseau.*moins cher"))]),
    "papiers": ([(FINDER, HOME / "Mes papiers")], [
        ("Retrouve mon contrat de travail", says(r"scan0044")),
        ("Quand se termine mon abonnement à la salle de sport ?", says(r"\d")),
        ("Combien il y a sur mon livret d'épargne ?", says(r"5 ?3\d\d"))]),
    "tri": ([(FINDER, SORTED)], [
        ("Mets de l'ordre dans ces fichiers", lambda seen: len(folders()) >= 6 and len(tree(SORTED)) == BEFORE["count"], "yes"),
        ("Annule", lambda seen: tree(SORTED) == BEFORE["names"])]),
    "lettre": ([(TEXTEDIT, HOME / "Lettre à Paul.txt")], [
        ("Corrige les fautes", text(r"votre accueil", r"enfants ont adore", r"en parlent", r"disponible", r"dejeuner a la maison")),
        ("Remplace Paul par Karim", both(text(r"bonjour karim"), lambda seen: "Paul," not in seen["text"])),
        ("Il fait combien de mots, ce texte ?", says(r"\b39\b"))]),
    "mac": ([(SAFARI, page("encyclo"))], [
        ("Ça fait combien, 15 % de 84 ?", says(r"12,6")),
        ("Il est quelle heure à Montréal ?", says(r"montreal")),
        ("Quel jour tombe le 14 juillet 2027 ?", says(r"mercredi")),
        ("10 miles, ça fait combien de kilomètres ?", says(r"\b16")),
        ("Combien de temps d'ici à Rennes en train ?", both(window(r"maps|plans"), says(r"rennes"))),
        ("Quel temps fait-il à Nantes ?", both(window(r"nantes"), says(r"nantes"))),
        ("Mets Safari à gauche et TextEdit à droite", says(r"completed")),
        ("Ouvre la Calculette", window(r"^calcul"))]),
    "tableau": ([(FINDER, HOME / "Factures 2026")], [
        ("Mets toutes ces factures dans un tableau", both(window(r"^numbers"), says(r"22 factures", r"4 142,92")))]),
}
if os.environ.get("DAY"):
    def judge(item):
        tests = [make(*item[key]) for key, make in (("says", says), ("window", window), ("text", text)) if item.get(key)]
        if item.get("drawn"): tests.append(drawn(item["drawn"]))
        # Two ways of doing it that are both right: one is enough.
        ways = [judge(way) for way in item.get("any", [])]
        if ways: tests.append(lambda seen: any(way(seen) for way in ways))
        if not tests: raise SystemExit(f"nothing to judge {item.get('ask')!r} by")
        return both(*tests)
    blind = json.loads((ROOT / f"bench/french/journee-{os.environ['DAY']}.json").read_text(encoding="utf-8"))["scenes"]
    SCENES = {name: (SCENES[name][0], [(item["ask"], judge(item)) for item in items]) for name, items in blind.items()}
wanted = sys.argv[2:] or list(SCENES)


def script(text):
    done = subprocess.run(["osascript", "-e", text], capture_output=True, text=True, timeout=20)
    return done.stdout.strip()


def idle():
    if '"IOConsoleLocked" = Yes' in subprocess.run(["ioreg", "-n", "Root", "-d1"], capture_output=True, text=True).stdout: return 0
    out = subprocess.run(["ioreg", "-c", "IOHIDSystem"], capture_output=True, text=True).stdout
    return int(next(line for line in out.splitlines() if "HIDIdleTime" in line).split()[-1]) / 1e9


class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *_): pass


DIR.mkdir(parents=True, exist_ok=True)
made = DIR / "papiers"
if not (made / "factures").exists():
    subprocess.run([sys.executable, str(ROOT / "scripts/papiers.py"), str(made)], check=True, stdout=subprocess.DEVNULL)
    subprocess.run([sys.executable, str(ROOT / "bench/french/dossier.py"), str(made / "vrac")], check=True, stdout=subprocess.DEVNULL)
# Made by this script or by filme.py, and by nothing else.
if HOME.exists(): shutil.rmtree(HOME)
for there, name in (("factures", "Factures 2026"), ("devis", "Devis toiture"), ("dossier", "Dossier location"), ("vrac/b", "Mes papiers"), ("vrac/a", "À trier")):
    shutil.copytree(made / there, HOME / name)
(HOME / "Lettre à Paul.txt").write_text(LETTER, encoding="utf-8")
BEFORE = {"names": tree(SORTED), "count": len(tree(SORTED))}
time.sleep(5)  # Spotlight reads them.

place = DIR / "place"
if not place.exists(): subprocess.run(["swiftc", "-O", str(ROOT / "scripts/place.swift"), "-o", str(place)], check=True)
move = lambda *what: subprocess.run([str(place), *map(str, what)], capture_output=True, text=True).stdout.strip()

lines, expected = [], []
for scene in wanted:
    fronts, asks = SCENES[scene]
    lines += [f"front {bundle} {where}" for bundle, where in fronts]
    for request, test, *more in asks:
        expected.append((scene, request, test))
        lines.append(f"ask {request}")
        lines += ["yes"] * len(more) + ["read", REST]
steps, log = DIR / "journee.txt", DIR / "journee.log"
steps.write_text("\n".join(lines) + "\n", encoding="utf-8")
log.unlink(missing_ok=True)
print(f"{len(expected)} requests; waits until nobody uses the Mac", flush=True)
while idle() < IDLE: time.sleep(1)
server = http.server.ThreadingHTTPServer(("127.0.0.1", PORT), partial(Quiet, directory=str(ROOT / "site/film")))
threading.Thread(target=server.serve_forever, daemon=True).start()
script(f'tell application "Safari" to make new document with properties {{URL:"{page("encyclo")}"}}')
time.sleep(1.5)
number = script('tell application "Safari" to get id of front window')
had = subprocess.run(["pgrep", "-x", "Calculator"], capture_output=True, text=True).stdout
was = move(NUMBERS, "-", "count")
if "tableau" in wanted and was not in ("0", "no app"): raise SystemExit("Numbers has windows open: they are not mine to touch")
trial = subprocess.Popen(["bash", str(ROOT / "scripts/essai_reel.sh"), str(steps), "0"], env={**os.environ, "SURVOLE_FILES": str(HOME), "SURVOLE_PATIENCE": "45"}, stdout=subprocess.DEVNULL)
results, seen, now = [], 0, None
try:
    while True:
        over = trial.poll() is not None
        found = log.read_text(encoding="utf-8", errors="replace").splitlines() if log.exists() else []
        for line in found[seen:]:
            if re.search(r"\] \d+/\d+ ask ", line): now = {"says": "", "window": "", "text": "", "seconds": 0.0, "why": "", "models": 0, "model_ms": 0}
            if now is None: continue
            if hit := re.search(r"\] ([\d.]+) s, in front: [^,]*, says: (.*)", line): now["seconds"] += float(hit[1]); now["says"] += " " + hit[2]
            elif "] window: " in line: now["window"] = line.split("] window: ")[1]
            elif "] text: " in line: now["text"] = line.split("] text: ")[1]
            elif "] why: " in line: now["why"] = line.split("] why: ")[1][:300]
            elif hit := re.search(r"\] model: (\d+) ms", line): now["models"] += 1; now["model_ms"] += int(hit[1])
            elif REST in line:
                scene, request, test = expected[len(results)]
                now |= {"scene": scene, "request": request, "ok": bool(test(now))}
                results.append(now)
                print(("ok  " if now["ok"] else "RATÉ"), f"{now['seconds']:5.1f} s ", request, "" if now["ok"] else f"\n       {now['says'][:300]} | {now['window'][:80]}", flush=True)
                now = None
        seen = len(found)
        if over: break
        time.sleep(0.1)
finally:
    # Only what was opened here.
    if number: script(f'tell application "Safari" to close window id {number}')
    script(f'''tell application "Finder"
repeat with w in (get Finder windows)
try
if POSIX path of (target of w as alias) starts with "{HOME}" then close w
end try
end repeat
end tell''')
    if "lettre" in wanted or "mac" in wanted: move(TEXTEDIT, "Lettre", "close")
    if "tableau" in wanted:
        move(NUMBERS, "Tableau", "close")
        time.sleep(1)
        if was == "no app" and move(NUMBERS, "-", "count") == "0": subprocess.run(["pkill", "-x", "Numbers"])
    if "mac" in wanted and not had: subprocess.run(["pkill", "-x", "Calculator"])
    server.shutdown()
    for left in ("journee.json",): (DIR / left).write_text(json.dumps([{k: v for k, v in r.items() if k != "text"} for r in results], ensure_ascii=False, indent=1), encoding="utf-8")
right, times = sum(r["ok"] for r in results), sorted(r["seconds"] for r in results)
if results:
    head = f"{right}/{len(results)} requests done, median {times[len(times) // 2]:.1f} s, slowest {times[-1]:.1f} s, {sum(r['models'] > 0 for r in results)} with a model"
    rows = "\n".join(f"| {'✓' if r['ok'] else '✗'} | {r['request']} | {r['seconds']:.1f} s | {r['models']} |" for r in results)
    (DIR / "journee.md").write_text(f"{head}\n\n| | Request | Time | Model calls |\n|---|---|---|---|\n{rows}\n", encoding="utf-8")
    print(head)
