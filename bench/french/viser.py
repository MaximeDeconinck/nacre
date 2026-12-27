#!/usr/bin/env python3
"""Which model best shows where a thing is: 62 targets in windows of real apps.

    python3 bench/french/viser.py CAPTURES MODEL.gguf MMPROJ.gguf [--d1] [--side 1280] [--out OUT.json] [-- llama-server options]

CAPTURES holds, per app, `<bundle id>.png` and `<bundle id>.json` (controls with
their places, read from accessibility). They show the person's own Mac, so
they are never kept in the repo: make them again with your own windows. A
target is right when the point falls in the frame of its control.
"""
import argparse, base64, io, json, pathlib, re, statistics as st, subprocess, sys, time, urllib.request as u
from PIL import Image

TARGETS = {
    "com.apple.calculator": [("la touche pour tout effacer", "Tout effacer"), ("le signe divisé", "Diviser"), ("le chiffre 7", "7"), ("la touche égal", "Égale"), ("le pour cent", "Pour cent"), ("le signe plus", "Ajouter"), ("la touche plus ou moins", "Changer de signe"), ("la virgule", "Point"), ("la touche multiplier", "Multiplier")],
    "com.apple.clock": [("l'onglet des alarmes", "Alarmes"), ("le chronomètre", "Chronomètre"), ("le bouton démarrer", "Démarrer"), ("le bouton plus en haut à droite", "role:AXMenuButton"), ("le choix de la sonnerie", "Radial (par défaut)")],
    "com.apple.Maps": [("le bouton pour zoomer", "Agrandir"), ("le bouton pour dézoomer", "Réduire"), ("la boussole", "Boussole"), ("le bouton 3D", "Mode 3D"), ("la flèche de ma position", "Localisation"), ("ma photo de profil", "profil"), ("les jumelles", "Vue à 360°"), ("le bouton pour changer de type de carte", "Modes Plan"), ("la barre de recherche", "Plans d’Apple"), ("partager ma position", "Partager sa position"), ("la température", "starts:ciel couvert")],
    "com.apple.Music": [("le bouton lecture", "Lire"), ("la chanson suivante", "Suivant"), ("la chanson précédente", "Précédent"), ("la lecture aléatoire", "ordre non aléatoire"), ("le bouton répéter", "ne pas répéter"), ("le volume", "Volume"), ("les paroles", "Paroles"), ("la file d'attente", "file d’attente")],
    "com.apple.systempreferences": [("le wifi", "Wi-Fi"), ("la batterie", "Batterie"), ("le fond d'écran", "Fond d’écran"), ("la flèche retour", "Revenir"), ("le stockage", "Stockage"), ("l'alerte sur iCloud plein", "Votre stockage iCloud est saturé"), ("les réglages d'apparence", "Apparence"), ("le bluetooth", "Bluetooth")],
    "com.apple.Dictionary": [("la flèche pour revenir en arrière", "Précédent"), ("le bouton pour écrire plus gros", "Augmenter la taille du texte"), ("le bouton pour écrire plus petit", "Réduire la taille du texte"), ("l'onglet Wikipédia", "Wikipédia"), ("la loupe", "Rechercher")],
    "com.apple.FontBook": [("le bouton de la barre latérale", "Masquer la barre latérale"), ("l'affichage en grille", "Afficher sous forme de grille"), ("l'affichage en liste", "Afficher sous forme de liste"), ("le curseur de taille", "Ajuster la taille de la police"), ("le bouton d'informations", "Afficher la sous-fenêtre d’informations"), ("la recherche", "role:AXTextField")],
    "com.apple.AppStore": [("l'onglet des jeux", "Jouer"), ("les mises à jour", "starts:Mises à jour"), ("les catégories", "Catégories"), ("le champ de recherche", "role:AXTextField")],
    "com.apple.weather": [("le bouton de la barre latérale", "Barre latérale"), ("la météo de Nantes", "starts:Nantes"), ("la prévision de dimanche", "starts:Dimanche"), ("la météo de Bruxelles", "starts:Bruxelles"), ("la case du ressenti", "starts:Ressenti")],
    "com.apple.VoiceMemos": [("le bouton continuer", "Continuer")],
}
PROMPT = ('Point to {} in this window. Answer in JSON as a list with one point: [{{"point_2d": [x, y], "label": "<short label>"}}], '
          "with x and y as integers normalized to 0-1000.")


def frame(controls, wanted):
    for c in controls:
        name = (c["title"] or c["description"]).replace("\u00a0", " ").strip()
        if wanted.startswith("role:") and c["role"] == wanted[5:] or wanted.startswith("starts:") and name.startswith(wanted[7:]) or name == wanted: return c


def post(port, path, body):
    return json.load(u.urlopen(u.Request(f"http://127.0.0.1:{port}/{path}", json.dumps(body).encode(), {"Content-Type": "application/json"}), timeout=120))


def main():
    root = pathlib.Path(__file__).resolve().parents[2]
    extra = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    for name in ("captures", "model", "mmproj"): ap.add_argument(name)
    ap.add_argument("--d1", action="store_true"); ap.add_argument("--side", type=int, default=1280); ap.add_argument("--out"); ap.add_argument("--port", type=int, default=8234)
    a = ap.parse_args(sys.argv[1:sys.argv.index("--")] if "--" in sys.argv else None)
    more = ["-b", "8192", "-ub", "8192"] if a.d1 else []
    server = subprocess.Popen([str(root / "models/llama/llama-server"), "-m", a.model, "--mmproj", a.mmproj, "--host", "127.0.0.1", "--port", str(a.port), "-ngl", "99", "-c", "16384" if a.d1 else "8192", "-np", "1", "--no-ui"] + more + extra,
                              stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    results = []
    try:
        began = time.time()
        while True:
            if server.poll() is not None or time.time() - began > 60: sys.exit("the server did not start")
            try: u.urlopen(f"http://127.0.0.1:{a.port}/health", timeout=1); break
            except OSError: time.sleep(0.1)
        for app, targets in TARGETS.items():
            folder = pathlib.Path(a.captures)
            if not (folder / f"{app}.png").exists(): print("no capture of", app); continue
            window = json.loads((folder / f"{app}.json").read_text()); picture = Image.open(folder / f"{app}.png").convert("RGB"); picture.thumbnail((a.side, a.side))
            data = io.BytesIO(); picture.save(data, "JPEG", quality=88); url = "data:image/jpeg;base64," + base64.b64encode(data.getvalue()).decode()
            for said, wanted in targets:
                c = frame(window["controls"], wanted)
                if not c: print("  no control", app, wanted); continue
                t, point, raw = time.time(), None, ""
                if a.d1:
                    answer = post(a.port, "v1/systemone", {"state": None, "images": [url], "questions": {"q": {"type": "box", "instructions": f"Where is {said}?"}}})["answers"]["q"]
                    raw, box = json.dumps(answer)[:160], answer.get("box")
                    if box: point = ((box["left"] + box["right"]) / 2, (box["top"] + box["bottom"]) / 2)
                else:
                    raw = post(a.port, "v1/chat/completions", {"messages": [{"role": "user", "content": [{"type": "image_url", "image_url": {"url": url}}, {"type": "text", "text": PROMPT.format(said)}]}],
                               "temperature": 0, "max_tokens": 120, "cache_prompt": False, "chat_template_kwargs": {"enable_thinking": False}})["choices"][0]["message"]["content"]
                    numbers = re.search(r'"(?:point|bbox)_2d"\s*:\s*\[\s*([\d.,\s]+)\]', raw)
                    if numbers:
                        n = [float(x) / 1000 for x in numbers[1].split(",") if x.strip()]
                        point = (n[0], n[1]) if len(n) == 2 else ((n[0] + n[2]) / 2, (n[1] + n[3]) / 2) if len(n) == 4 else None
                x, y = (point[0] * window["width"], point[1] * window["height"]) if point else (-99, -99)
                right = c["x"] - 2 <= x <= c["x"] + c["w"] + 2 and c["y"] - 2 <= y <= c["y"] + c["h"] + 2
                away = max(c["x"] - x, x - c["x"] - c["w"], c["y"] - y, y - c["y"] - c["h"], 0)
                results.append({"app": app, "said": said, "right": right, "away": round(away), "time": time.time() - t, "raw": raw})
    finally:
        server.terminate(); server.wait()
    if a.out: pathlib.Path(a.out).write_text(json.dumps(results, ensure_ascii=False, indent=1))
    print(f"{pathlib.Path(a.model).name}, {a.side} px: {sum(r['right'] for r in results)}/{len(results)} in the control, {st.median(r['time'] for r in results):.2f} s each")
    for r in results:
        if not r["right"]: print(f"  NO {r['app'][10:]}: {r['said']} ({r['away']} pt away) {r['raw'][:110]!r}")


main()
