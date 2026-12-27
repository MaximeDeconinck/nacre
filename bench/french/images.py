#!/usr/bin/env python3
"""Which small model answers best about what only shows: 48 questions on 22 windows.

    python3 bench/french/images.py MODEL.gguf MMPROJ.gguf [--out OUT.json] [--keep DIR]
        [--server models/llama/llama-server] [llama-server options after --]

Same prompt, picture size and settings as Eyes.swift and Writer.swift. The
photos are those macOS ships for its accounts: read here, never copied into the
repo. An answer is right when it fits `must` and not `never`; read the wrong
ones, a pattern can miss a good wording.
"""
import argparse, base64, io, json, math, pathlib, re, statistics as st, subprocess, sys, tempfile, time, urllib.request as u
from PIL import Image, ImageDraw, ImageFont

root = pathlib.Path(__file__).resolve().parents[2]
extra = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ap = argparse.ArgumentParser()
ap.add_argument("model"); ap.add_argument("mmproj"); ap.add_argument("--out"); ap.add_argument("--keep")
ap.add_argument("--server", default=str(root / "models/llama/llama-server")); ap.add_argument("--port", type=int, default=8233)
A = ap.parse_args(sys.argv[1:sys.argv.index("--")] if "--" in sys.argv else None)
source = (root / "swift/Sources/SkyfallCore/Eyes.swift").read_text()
prompt = re.search(r'static let prompt = """\n(.*?)\n\s*"""', source, re.S)[1]
prompt = re.sub(r"\\\n\s*", "", "\n".join(line.strip() if not line.rstrip().endswith("\\") else line.strip() for line in prompt.split("\n")))

folder = "/System/Library/Fonts/Supplemental/"
def font(size, name="Arial.ttf"): return ImageFont.truetype(folder + name, size)
INK, GREY = "#1d1d1f", "#6e6e73"

def window(title, body):
    """The picture in a window of the Mac, as the app captures it."""
    frame = Image.new("RGB", (body.width, body.height + 52), "#ececec")
    draw = ImageDraw.Draw(frame)
    for i, colour in enumerate(("#ff5f57", "#febc2e", "#28c840")): draw.ellipse((18 + i * 24, 19, 32 + i * 24, 33), fill=colour)
    draw.text((110, 26), title, font=font(18, "Arial Bold.ttf"), fill=INK, anchor="lm")
    frame.paste(body, (0, 52))
    return frame

def page(width, height, colour="white"):
    body = Image.new("RGB", (width, height), colour)
    return body, ImageDraw.Draw(body)

def digits():
    body, _ = page(1500, 760, "#eaf6ff")
    for n, colour in enumerate(["#7e57c2", "#ff9800", "#26a69a", "#ec407a", "#42a5f5", "#8d6e63", "#9ccc65", "#e53935", "#fdd835", "#5c6bc0"]):
        tile = Image.new("RGBA", (300, 380), (0, 0, 0, 0)); d = ImageDraw.Draw(tile)
        d.text((150, 180), str(n), font=font(270, "Comic Sans MS Bold.ttf"), fill=colour, anchor="mm", stroke_width=12, stroke_fill="#222222")
        for x in (120, 180): d.ellipse((x - 20, 105, x + 20, 145), fill="white", outline="black", width=4); d.ellipse((x - 7, 120, x + 7, 134), fill="black")
        tile = tile.rotate((-14, 9, -6, 12, -10)[n % 5], resample=Image.BICUBIC); body.paste(tile, (n % 5 * 300, n // 5 * 380), tile)
    return body

def bars():
    body, d = page(1400, 850)
    d.text((700, 50), "Ventes par mois", font=font(44), fill=INK, anchor="mm")
    for i, (month, h) in enumerate([("Janvier", 260), ("Février", 340), ("Mars", 300), ("Avril", 610), ("Mai", 420), ("Juin", 180)]):
        x = 110 + i * 210; d.rectangle((x, 740 - h, x + 130, 740), fill="#2f6bff"); d.text((x + 65, 780), month, font=font(32), fill=INK, anchor="mm")
    d.line((70, 740, 1350, 740), fill=INK, width=4)
    return body

def pie():
    body, d = page(1200, 760)
    d.text((600, 50), "Dépenses de novembre", font=font(40), fill=INK, anchor="mm")
    start = -90
    for i, (name, share, colour) in enumerate([("Logement", 46, "#1e88e5"), ("Courses", 27, "#43a047"), ("Transports", 18, "#fb8c00"), ("Loisirs", 9, "#e53935")]):
        d.pieslice((90, 120, 690, 720), start, start + share * 3.6, fill=colour, outline="white", width=4); start += share * 3.6
        d.rectangle((800, 250 + i * 80, 840, 290 + i * 80), fill=colour); d.text((865, 270 + i * 80), name, font=font(34), fill=INK, anchor="lm")
    return body

def curve():
    body, d = page(1300, 760)
    d.text((650, 45), "Température de la semaine", font=font(38), fill=INK, anchor="mm")
    days = ["lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche"]; values = [6, 9, 13, 21, 15, 12, 10]
    points = [(140 + i * 170, 660 - v * 26) for i, v in enumerate(values)]
    for v in (0, 5, 10, 15, 20): d.line((110, 660 - v * 26, 1200, 660 - v * 26), fill="#dddddd", width=2); d.text((95, 660 - v * 26), f"{v}°", font=font(26), fill=GREY, anchor="rm")
    d.line(points, fill="#e53935", width=7)
    for (x, y), day in zip(points, days): d.ellipse((x - 9, y - 9, x + 9, y + 9), fill="#e53935"); d.text((x, 700), day, font=font(26), fill=INK, anchor="mm")
    return body

def invoice():
    body, d = page(1000, 1150)
    for y, text, size in [(80, "FACTURE n° 2026-118", 46), (160, "Date : 12 décembre 2026", 30), (300, "Chaise de bureau          229,00 €", 32),
        (360, "Lampe                              86,50 €", 32), (420, "Livraison                          39,00 €", 32), (540, "Total à payer : 354,50 €", 42)]:
        d.text((80, y), text, font=font(size), fill="#111111")
    return body

def alert():
    body, d = page(1200, 700, "#5b7fa6")
    d.rounded_rectangle((300, 150, 900, 550), 24, fill="#f6f6f6")
    d.polygon([(600, 185), (560, 255), (640, 255)], fill="#febc2e"); d.text((600, 232), "!", font=font(44, "Arial Bold.ttf"), fill="white", anchor="mm")
    for y, text, f in [(300, "Le disque « Sauvegarde » n’a pas", font(26, "Arial Bold.ttf")), (334, "été éjecté correctement.", font(26, "Arial Bold.ttf")),
        (385, "Éjectez « Sauvegarde » avant de le", font(22)), (415, "débrancher ou de l’éteindre.", font(22))]: d.text((600, y), text, font=f, fill=INK, anchor="mm")
    for x, text, colour, ink in [(340, "Ignorer", "#dddddd", INK), (620, "En savoir plus", "#0a7aff", "white")]:
        d.rounded_rectangle((x, 470, x + 240, 515), 10, fill=colour); d.text((x + 120, 492), text, font=font(22), fill=ink, anchor="mm")
    return body

def week():
    body, d = page(1400, 850)
    for i, day in enumerate(["lun. 14", "mar. 15", "mer. 16", "jeu. 17", "ven. 18"]):
        x = 110 + i * 255; d.text((x + 125, 40), day, font=font(26), fill=INK, anchor="mm"); d.line((x, 70, x, 850), fill="#dddddd", width=2)
    for h in range(9, 19): d.text((95, 90 + (h - 9) * 78), f"{h}:00", font=font(20), fill=GREY, anchor="rm"); d.line((110, 90 + (h - 9) * 78, 1385, 90 + (h - 9) * 78), fill="#eeeeee", width=2)
    for day, start, length, name, colour in [(0, 10, 1, "Réunion d’équipe", "#1e88e5"), (1, 14, 2, "Dentiste", "#e53935"), (3, 12, 1, "Déjeuner Inès", "#43a047"), (3, 16, 1.5, "Visio banque", "#8e24aa"), (4, 9, 3, "Formation Excel", "#fb8c00")]:
        x, y = 114 + day * 255, 92 + (start - 9) * 78; d.rounded_rectangle((x, y, x + 246, y + length * 78 - 5), 8, fill=colour); d.text((x + 12, y + 20), name, font=font(23, "Arial Bold.ttf"), fill="white", anchor="lm")
    return body

def grid():
    body, d = page(1200, 560)
    rows = [["", "Lundi", "Mardi", "Mercredi"], ["Accueil", "Nora", "Paul", "Nora"], ["Caisse", "Hugo", "Lina", "Paul"], ["Réserve", "Lina", "Hugo", "—"]]
    for r, row in enumerate(rows):
        for c, text in enumerate(row):
            x, y = 40 + c * 280, 50 + r * 115; d.rectangle((x, y, x + 280, y + 115), outline="#bbbbbb", width=2, fill="#eef3fb" if r == 0 or c == 0 else "white")
            d.text((x + 140, y + 57), text, font=font(34, "Arial Bold.ttf" if r == 0 or c == 0 else "Arial.ttf"), fill=INK, anchor="mm")
    return body

def shapes():
    body, d = page(1200, 700)
    d.ellipse((90, 220, 340, 470), fill="#e53935"); d.rectangle((480, 220, 730, 470), fill="#1e88e5")
    for x, y in [(860, 120), (980, 330), (860, 520)]: d.polygon([(x, y + 110), (x + 65, y), (x + 130, y + 110)], fill="#43a047")
    return body

def sign():
    body, d = page(1200, 800, "#8a6a4f")
    for y in range(0, 800, 100): d.line((0, y, 1200, y), fill="#7a5c43", width=5)
    tile = Image.new("RGBA", (760, 460), (0, 0, 0, 0)); t = ImageDraw.Draw(tile)
    t.rounded_rectangle((10, 10, 750, 450), 30, fill="#23402f", outline="#e9dcc0", width=8)
    for y, text, size in [(90, "Chez Marcelle", 70), (200, "Ouvert de 8 h à 19 h", 46), (280, "Fermé le mercredi", 46), (370, "Pain au levain, brioches", 40)]: t.text((380, y), text, font=font(size, "Chalkduster.ttf"), fill="#f6efdf", anchor="mm")
    tile = tile.rotate(-5, resample=Image.BICUBIC, expand=True); body.paste(tile, (200, 140), tile)
    return body

def photo(name):
    def drawn():
        # Pillow does not read HEIC; macOS does.
        with tempfile.TemporaryDirectory() as folder:
            subprocess.run(["sips", "-s", "format", "png", f"/Library/User Pictures/{name}.heic", "--out", folder + "/p.png"], check=True, capture_output=True)
            picture = Image.open(folder + "/p.png").convert("RGB")
        body, _ = page(1000, 760, "#f5f5f5"); picture.thumbnail((700, 700)); body.paste(picture, ((1000 - picture.width) // 2, (760 - picture.height) // 2))
        return body
    return drawn

unseen = r"\bpas\b|aucun|n['’]est (?:pas|ni)|ne (?:vois|figure)|absent"
cases = [
    ("chiffres.jpg", digits, [("ça fait combien la somme de tous ces chiffres ?", r"\b45\b"), ("de quelle couleur est le 7 ?", "rouge"), ("il y a combien de chiffres ?", r"\b10\b|\bdix\b"), ("quel chiffre est jaune ?", r"\b8\b|huit")]),
    ("ventes.png", bars, [("c'est quel mois le meilleur sur ce graphique ?", "avril"), ("et le plus faible c'est lequel ?", "juin"), ("mai c'est mieux ou moins bien que mars ?", "mieux|sup[ée]rieur|plus (?:haut|[ée]lev|grand|de)|meilleur"), ("il y a combien de mois ?", r"\b6\b|\bsix\b")]),
    ("depenses.png", pie, [("où part le plus d'argent ?", "logement"), ("c'est quoi la plus petite part ?", "loisirs"), ("de quelle couleur sont les transports ?", "orange"), ("je dépense plus en courses ou en transports ?", "(?:plus|davantage)[^.]*courses|courses[^.]*(?:plus|sup)|^courses")]),
    ("meteo.png", curve, [("quel jour il fait le plus chaud ?", "jeudi"), ("il fait combien lundi à peu près ?", r"\b(?:5|6|7)\b|cinq|six|sept"), ("ça monte ou ça descend après jeudi ?", "descend|baisse|diminue"), ("c'est quel jour le plus froid ?", "lundi")]),
    ("facture.png", invoice, [("c'est quoi le total de cette facture ?", r"354[,.]50"), ("la lampe a coûté combien ?", r"86[,.]50"), ("elle est de quand ?", r"12 d[ée]cembre"), ("c'est quoi le numéro de téléphone du vendeur ?", unseen)]),
    ("Finder", alert, [("il dit quoi ce message ?", "[ée]ject|d[ée]branch"), ("c'est quel disque ?", "sauvegarde"), ("c'est quoi le bouton bleu ?", "en savoir plus")]),
    ("Calendrier", week, [("c'est quel jour le dentiste ?", "mardi|mar\\. ?15|\\b15\\b"), ("il est à quelle heure le dentiste ?", r"\b14\b|quatorze"), ("j'ai quoi jeudi ?", "in[èe]s|banque"), ("quel jour je n'ai rien ?", "mercredi|mer\\.|\\b16\\b")]),
    ("planning.png", grid, [("qui est à la caisse mardi ?", "lina"), ("qui est à l'accueil lundi ?", "nora"), ("Hugo est où mardi ?", "r[ée]serve")]),
    ("formes.png", shapes, [("il y a combien de triangles ?", r"\b3\b|trois"), ("c'est quoi à gauche ?", "cercle|rond|disque"), ("de quelle couleur est le carré ?", "bleu")]),
    ("boulangerie.jpg", sign, [("c'est ouvert le mercredi ?", "non|ferm[ée]"), ("ça ferme à quelle heure ?", r"\b19\b"), ("comment s'appelle ce magasin ?", "marcelle"), ("c'est combien la baguette ?", unseen)]),
] + [(f"photo-{i}.jpg", photo(name), [(question, must)]) for i, (name, question, must) in enumerate([
    ("Animals/Owl", "c'est quel animal ?", "hibou|chouette"), ("Animals/Zebra", "c'est quoi cet animal ?", "z[èe]bre"), ("Animals/Penguin", "c'est quel animal ?", "manchot|pingouin"),
    ("Animals/Parrot", "c'est quoi cet oiseau ?", "perroquet|\\bara\\b"), ("Flowers/Sunflower", "c'est quoi comme fleur ?", "tournesol"), ("Flowers/Dandelion", "c'est quelle plante ?", "pissenlit"),
    ("Instruments/Violin", "c'est quel instrument ?", "violon"), ("Instruments/Turntable", "c'est quoi cet objet ?", "platine|tourne-disque|vinyle"), ("Sports/Basketball", "c'est un ballon de quoi ?", "basket"),
    ("Nature/Cactus", "c'est quoi cette plante ?", "cactus|cact"), ("Fun/Fortune Cookie", "c'est quoi sur la photo ?", "biscuit|cookie|g[âa]teau"),
])]

if A.keep: pathlib.Path(A.keep).mkdir(parents=True, exist_ok=True)
server = subprocess.Popen(
    [A.server, "-m", A.model, "--mmproj", A.mmproj, "--host", "127.0.0.1", "--port", str(A.port), "-ngl", "99", "-c", "8192", "-np", "1", "--no-ui"] + extra,
    stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
results = []
try:
    began = time.time()
    while True:
        if server.poll() is not None or time.time() - began > 60: sys.exit("the server did not start")
        try: u.urlopen(f"http://127.0.0.1:{A.port}/health", timeout=1); break
        except OSError: time.sleep(0.1)
    loaded = time.time() - began
    for title, drawn, questions in cases:
        picture = window(title, drawn()); picture.thumbnail((1280, 1280)); data = io.BytesIO(); picture.save(data, "JPEG", quality=88)
        if A.keep: (pathlib.Path(A.keep) / (pathlib.Path(title).stem + ".jpg")).write_bytes(data.getvalue())
        for question, must in questions:
            body = {"messages": [{"role": "system", "content": prompt}, {"role": "user", "content": [
                {"type": "image_url", "image_url": {"url": "data:image/jpeg;base64," + base64.b64encode(data.getvalue()).decode()}}, {"type": "text", "text": question}]}],
                "temperature": 0, "max_tokens": 200, "stream": True, "stop": ["\n---", "\n\n\n"], "cache_prompt": False, "chat_template_kwargs": {"enable_thinking": False}}
            t, first, text = time.time(), None, ""
            for line in u.urlopen(u.Request(f"http://127.0.0.1:{A.port}/v1/chat/completions", json.dumps(body).encode(), {"Content-Type": "application/json"}), timeout=120):
                if not line.startswith(b"data: {"): continue
                piece = ((json.loads(line[6:]).get("choices") or [{}])[0].get("delta") or {}).get("content")
                if piece: first = first or time.time() - t; text += piece
            text = text.split("</think>")[-1].strip()
            results.append({"picture": title, "question": question, "answer": text, "right": bool(re.search(must, text, re.I)), "first": first or 0, "total": time.time() - t})
    memory = int(subprocess.run(["ps", "-o", "rss=", "-p", str(server.pid)], capture_output=True, text=True).stdout or 0) / 1e6
finally:
    server.terminate(); server.wait()
if A.out: pathlib.Path(A.out).write_text(json.dumps(results, ensure_ascii=False, indent=1))
print(f"{pathlib.Path(A.model).name}: {sum(r['right'] for r in results)}/{len(results)}, first words {st.median(r['first'] for r in results):.2f} s, whole answer {st.median(r['total'] for r in results):.2f} s"
      f" (at most {max(r['total'] for r in results):.1f}), loaded in {loaded:.1f} s, resident {memory:.1f} GB")
for r in results:
    if not r["right"]: print(f"  NO {r['picture']}: {r['question']} -> {r['answer'][:220]!r}")
