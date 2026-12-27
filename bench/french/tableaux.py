#!/usr/bin/env python3
"""Pictures of tables and of plain text, with what they say.

    python3 bench/french/tableaux.py OUT_DIR      writes the pictures and OUT_DIR/attendu.json
    skyfall bench pictures OUT_DIR
"""
import json, pathlib, random, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

out = pathlib.Path(sys.argv[1]).resolve()
out.mkdir(parents=True, exist_ok=True)
fonts = "/System/Library/Fonts/Supplemental/"
font = lambda size, name="Arial.ttf": ImageFont.truetype(fonts + name, size)
random.seed(7)

tables = {
    # name: (rows, look)
    "devis": ([["Désignation", "Quantité", "Prix unitaire", "Total"], ["Peinture blanche 10 L", "2", "54,90 €", "109,80 €"], ["Rouleau", "3", "7,50 €", "22,50 €"], ["Bâche de protection", "1", "4,20 €", "4,20 €"], ["Main-d'œuvre", "6", "38,00 €", "228,00 €"]], "grille"),
    "horaires": ([["Ligne", "Départ", "Arrivée", "Quai"], ["TER 17214", "07:42", "08:31", "3"], ["TER 17218", "08:12", "09:01", "5"], ["TGV 6643", "08:58", "10:56", "1"]], "nu"),
    "notes": ([["Élève", "Maths", "Français", "Histoire"], ["Inès", "14", "16", "12"], ["Malo", "9", "13", "15"], ["Jeanne", "17", "11", "14"], ["Aymeric", "12", "12", "10"]], "sombre"),
    "photo": ([["Mois", "Eau", "Électricité"], ["Janvier", "31,20", "88,40"], ["Février", "29,75", "91,10"], ["Mars", "33,05", "72,60"], ["Avril", "30,10", "58,90"]], "photo"),
    "tarifs": ([["Formule", "1 mois", "3 mois", "1 an"], ["Piscine", "32 €", "85 €", "290 €"], ["Salle de sport", "29 €", "79 €", "260 €"], ["Les deux", "49 €", "135 €", "450 €"]], "couleur"),
    "contacts": ([["Nom", "Téléphone", "Ville"], ["Garage Morel", "04 65 71 19 40", "Villeurbanne"], ["Dr Lefèvre", "04 65 71 55 81", "Lyon"], ["Plomberie Diaz", "06 39 98 27 33", "Bron"]], "nu"),
}
texts = {
    "affiche": ["Vide-grenier du quartier", "Dimanche 17 janvier 2027, de 9 h à 17 h", "Place des Tilleuls, 69003 Lyon", "Inscription : 04 65 71 12 45"],
    "recette": ["Tarte aux poires", "Préchauffer le four à 180 °C.", "Étaler la pâte, disposer 4 poires en tranches.", "Mélanger 2 œufs, 80 g de sucre et 20 cl de crème.", "Cuire 35 minutes."],
}


def rough(picture):
    """As taken by hand: turned a little, soft, unevenly lit."""
    picture = picture.rotate(1.8, resample=Image.BICUBIC, expand=True, fillcolor="#8a7a66")
    shade = Image.linear_gradient("L").resize(picture.size).point(lambda v: 170 + v // 3)
    picture = Image.composite(picture, Image.new("RGB", picture.size, "#3a3228"), shade)
    return picture.filter(ImageFilter.GaussianBlur(0.8))


for name, (rows, look) in tables.items():
    columns = len(rows[0])
    widths = [max(font(30).getlength(r[c]) for r in rows) + 60 for c in range(columns)]
    height, left, top = 64, 70, 130
    size = (int(sum(widths)) + 2 * left, top + height * len(rows) + 80)
    dark = look == "sombre"
    picture = Image.new("RGB", size, "#1e1e22" if dark else "white")
    draw = ImageDraw.Draw(picture)
    ink = "#f2f2f2" if dark else "#1b1b1b"
    draw.text((left, 50), {"devis": "Devis n° 2026-118", "photo": "Consommation 2026", "notes": "Notes du trimestre"}.get(name, name.capitalize()), font=font(38, "Arial Bold.ttf"), fill=ink)
    for r, row in enumerate(rows):
        x, y = left, top + r * height
        if look == "couleur":
            draw.rectangle((left, y, size[0] - left, y + height), fill="#0b6e4f" if r == 0 else ("#e6f4ee" if r % 2 else "white"))
        for c, cell in enumerate(row):
            if look in ("grille", "photo", "sombre"):
                draw.rectangle((x, y, x + widths[c], y + height), outline="#777777", width=2)
            right = c > 0 and look in ("grille", "nu", "photo")
            fill = "white" if look == "couleur" and r == 0 else ink
            draw.text((x + widths[c] - 24 if right else x + 20, y + height / 2), cell, font=font(30, "Arial Bold.ttf" if r == 0 else "Arial.ttf"), fill=fill, anchor="rm" if right else "lm")
            x += widths[c]
    (rough(picture) if look == "photo" else picture).save(out / f"{name}.png")
for name, lines in texts.items():
    picture = Image.new("RGB", (1200, 160 + 80 * len(lines)), "#fff4d6" if name == "affiche" else "white")
    draw = ImageDraw.Draw(picture)
    for i, line in enumerate(lines):
        draw.text((70, 70 + i * 80), line, font=font(46 if i == 0 else 34, "Arial Bold.ttf" if i == 0 else "Arial.ttf"), fill="#222222")
    (rough(picture) if name == "affiche" else picture).save(out / f"{name}.png")
(out / "attendu.json").write_text(json.dumps({"tables": {k: v[0] for k, v in tables.items()}, "texts": texts}, ensure_ascii=False, indent=1))
print(len(tables) + len(texts), "pictures in", out)
