#!/usr/bin/env python3
"""Pictures whose text cannot answer, and the trial that asks about them.

    python3 bench/french/vue.py OUT_DIR      writes the pictures and OUT_DIR/vue.txt
    bash scripts/essai_reel.sh OUT_DIR/vue.txt

A line "# attendu: <regex>" before an `ask` says what a right answer holds; the
app skips it, scripts/essai_reel.sh compares.
"""
import pathlib, sys
from PIL import Image, ImageDraw, ImageFont

out = pathlib.Path(sys.argv[1]).resolve()
out.mkdir(parents=True, exist_ok=True)
fonts = "/System/Library/Fonts/Supplemental/"
font = lambda size, name="Arial.ttf": ImageFont.truetype(fonts + name, size)

# Digits as cartoon characters: macOS does not recognise them as text.
colours = ["#7e57c2", "#ff9800", "#26a69a", "#ec407a", "#42a5f5", "#8d6e63", "#9ccc65", "#e53935", "#fdd835", "#5c6bc0"]
picture = Image.new("RGB", (1500, 760), "#eaf6ff")
for n, colour in enumerate(colours):
    tile = Image.new("RGBA", (300, 380), (0, 0, 0, 0))
    draw = ImageDraw.Draw(tile)
    draw.text((150, 180), str(n), font=font(270, "Comic Sans MS Bold.ttf"), fill=colour, anchor="mm", stroke_width=12, stroke_fill="#222222")
    for x in (120, 180):
        draw.ellipse((x - 20, 105, x + 20, 145), fill="white", outline="black", width=4)
        draw.ellipse((x - 7, 120, x + 7, 134), fill="black")
    draw.line((100, 305, 80, 355), fill="black", width=9)
    draw.line((200, 305, 220, 355), fill="black", width=9)
    tile = tile.rotate((-14, 9, -6, 12, -10)[n % 5], resample=Image.BICUBIC)
    picture.paste(tile, (n % 5 * 300, n // 5 * 380), tile)
picture.save(out / "chiffres.png")

# Bars without figures: only their height says which month is best.
picture = Image.new("RGB", (1400, 850), "white")
draw = ImageDraw.Draw(picture)
draw.text((700, 50), "Ventes par mois", font=font(44), fill="#222222", anchor="mm")
for i, (month, height) in enumerate([("Janvier", 260), ("Février", 340), ("Mars", 300), ("Avril", 610), ("Mai", 420), ("Juin", 180)]):
    x = 110 + i * 210
    draw.rectangle((x, 740 - height, x + 130, 740), fill="#2f6bff")
    draw.text((x + 65, 780), month, font=font(32), fill="#222222", anchor="mm")
draw.line((70, 740, 1350, 740), fill="#222222", width=4)
picture.save(out / "graphique.png")

picture = Image.new("RGB", (1000, 1200), "white")
draw = ImageDraw.Draw(picture)
for y, text, size in [
    (80, "FACTURE n° 2026-118", 46), (160, "Date : 12 décembre 2026", 30), (300, "Chaise de bureau          229,00 €", 32),
    (360, "Lampe                              86,50 €", 32), (420, "Livraison                          39,00 €", 32), (540, "Total à payer : 354,50 €", 42),
]:
    draw.text((80, y), text, font=font(size), fill="#111111")
picture.save(out / "facture.png")

asks = [
    ("chiffres.png", [("ça fait combien la somme de tous ces chiffres ?", r"\b45\b"), ("de quelle couleur est le 7 ?", "rouge")]),
    ("graphique.png", [("c'est quel mois le meilleur sur ce graphique ?", "avril"), ("et le plus faible c'est lequel ?", "juin"),
                       ("ça monte ou ça descend entre avril et juin ?", "descend|baisse|diminue")]),
    ("facture.png", [("c'est quoi le total de cette facture ?", r"354[,.]50"), ("elle est de quand ?", r"12 d[ée]cembre"),
                     # Nothing to do with the picture that is open.
                     ("quelle est la capitale de l'Australie ?", "canberra|google")]),
]
steps = []
for name, questions in asks:
    steps.append(f"front com.apple.Preview {out / name}")
    for question, wanted in questions:
        steps += [f"# attendu: {wanted}", f"ask {question}"]
(out / "vue.txt").write_text("\n".join(steps) + "\n", encoding="utf-8")
print(out / "vue.txt")

# Things to show, not to say: a wall of photos (those of macOS, read here and
# never kept in the repo) and a page with prices to add up.
import subprocess, tempfile
wall = Image.new("RGB", (1200, 1240), "white")
draw = ImageDraw.Draw(wall)
for n, name in enumerate(["Owl", "Zebra", "Penguin", "Parrot"]):
    with tempfile.TemporaryDirectory() as folder:
        subprocess.run(["sips", "-s", "format", "png", f"/Library/User Pictures/Animals/{name}.heic", "--out", folder + "/p.png"], check=True, capture_output=True)
        photo = Image.open(folder + "/p.png").convert("RGB").resize((520, 520))
    wall.paste(photo, (50 + n % 2 * 580, 60 + n // 2 * 590))
wall.save(out / "animaux.png")
(out / "cinema.html").write_text("""<!doctype html><meta charset="utf-8"><title>Cinéma Le Royal</title>
<h1>Cinéma Le Royal</h1><p>Tarif plein : 9,80 €. Moins de 14 ans : 6,50 €. Carte 10 places : 72 €, valable un an. Lunettes 3D : 1 €.</p>
<p>Séance du soir à 20 h 45, le film dure 2 h 10. Salle 3, au premier étage. Le bar ferme à 22 h.</p>""", encoding="utf-8")
(out / "montre.txt").write_text(f"""front com.apple.Preview {out / 'animaux.png'}
# attendu: hibou|chouette
ask c'est quel animal en haut à gauche ?
ask où est le zèbre ?
shot {out / 'zebre.png'}
ask entoure le perroquet
shot {out / 'perroquet.png'}
# attendu: ne vois pas
ask entoure le chien
ask efface les dessins
front com.apple.Safari {out / 'cinema.html'}
# attendu: 26,10
ask on est deux adultes et un enfant de 10 ans, ça fait combien ?
# attendu: premier|3
ask c'est dans quelle salle ?
# attendu: 7,2
ask avec la carte, la place revient à combien ?
""", encoding="utf-8")
print(out / "montre.txt")
