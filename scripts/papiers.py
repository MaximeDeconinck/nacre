"""The papers of the landing page: a year of a made-up person's bills, laid out
as companies lay them out, three quotes for a roof, and what a landlord asks
for. The amounts are added up here, so what is right is known.

    python3 scripts/papiers.py DIR     makes DIR/factures, DIR/devis, DIR/dossier and DIR/attendu.json
"""
import json, os, random, subprocess, sys, tempfile
from html import escape
from pathlib import Path

CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
WHO = ("Mme Camille Aubert", "8 rue du Port", "37000 Tours")
MONTHS = "janvier février mars avril mai juin juillet août septembre octobre novembre décembre".split()
long = lambda d: f"{int(d[:2])}{'er' if d[:2] == '01' else ''} {MONTHS[int(d[3:5]) - 1]} {d[6:]}"
euro = lambda x: f"{x:,.2f}".replace(",", " ").replace(".", ",") + " €"

# file, company, what it says of itself, colour, layout, number, day, lines, tax, note
VOLT = ("Voltéa Énergie", "Électricité verte pour la maison<br>Service client 02 99 00 00 10", "#0b7a55")
FIBRE = ("Filovia Télécom", "Fibre et mobile<br>N° client 8841 220", "#5b2bd6")
BILLS = [
    ("facture_01.pdf", *VOLT, "bande", "VE-26-0114", "14/01/2026", [("Abonnement Confort 6 kVA, 2 mois", 24.60), ("Consommation 498 kWh", 84.92)], 20, "Période du 10/11/2025 au 09/01/2026. Prélèvement le 28/01/2026."),
    ("document(7).pdf", *VOLT, "bande", "VE-26-0871", "13/03/2026", [("Abonnement Confort 6 kVA, 2 mois", 24.60), ("Consommation 552 kWh", 94.13)], 20, "Période du 10/01/2026 au 09/03/2026. Prélèvement le 27/03/2026."),
    ("F2026-0512.pdf", *VOLT, "bande", "VE-26-1532", "12/05/2026", [("Abonnement Confort 6 kVA, 2 mois", 24.60), ("Consommation 325 kWh", 55.42)], 20, "Période du 10/03/2026 au 09/05/2026. Prélèvement le 28/05/2026."),
    ("telechargement (2).pdf", *VOLT, "bande", "VE-26-2207", "11/07/2026", [("Abonnement Confort 6 kVA, 2 mois", 24.60), ("Consommation 204 kWh", 34.78)], 20, "Période du 10/05/2026 au 09/07/2026. Prélèvement le 28/07/2026."),
    ("telechargement (5).pdf", *VOLT, "bande", "VE-26-2960", "14/09/2026", [("Abonnement Confort 6 kVA, 2 mois", 24.60), ("Consommation 198 kWh", 33.76)], 20, "Période du 10/07/2026 au 09/09/2026. Prélèvement le 28/09/2026."),
    ("piece jointe 3.pdf", *VOLT, "bande", "VE-26-3718", "13/11/2026", [("Abonnement Confort 6 kVA, 2 mois", 24.60), ("Consommation 431 kWh", 73.49)], 20, "Période du 10/09/2026 au 09/11/2026. Prélèvement le 27/11/2026."),
    ("Invoice_8841.pdf", *FIBRE, "colonne", "FT 8841-02", "08/02/2026", [("Fibre 500 Mb/s", 24.99), ("Location de la box", 2.50)], 20, "Prélèvement automatique le 18 février."),
    ("Invoice_9127.pdf", *FIBRE, "colonne", "FT 8841-06", "08/06/2026", [("Fibre 500 Mb/s", 24.99), ("Location de la box", 2.50), ("Appels hors forfait", 2.49)], 20, "Prélèvement automatique le 18 juin."),
    ("Invoice_9803.pdf", *FIBRE, "colonne", "FT 8841-10", "08/10/2026", [("Fibre 500 Mb/s", 24.99), ("Location de la box", 2.50)], 20, "Prélèvement automatique le 18 octobre."),
    ("scan003.pdf", "Lefort Plomberie", "SARL au capital de 8 000 €<br>14 rue des Tanneurs, 37000 Tours", "#1d4e89", "classique", "F-2291", "03/10/2026", [("Recherche de fuite sous évier", 59.09), ("Remplacement du siphon", 38.64), ("Main-d'œuvre, 1 h 30", 70.90)], 10, "À régler sous 30 jours."),
    ("garage.pdf", "Garage Perrin", "Mécanique toutes marques<br>5 rue Haute, 37100 Tours", "#b3261e", "classique", "1180", "22/04/2026", [("2 pneus avant 205/55 R16", 178.00), ("Montage et équilibrage", 36.00), ("Vidange et filtres", 130.00)], 20, "Véhicule : berline, 84 210 km."),
    ("fac_chaudiere.pdf", "Chauffage Delmas et fils", "Chauffagistes depuis 1984<br>ZA des Granges, 37550 Saint-Avertin", "#c2410c", "classique", "26-311", "05/11/2026", [("Remplacement du circulateur", 890.00), ("Main-d'œuvre, 3 h 30", 246.27)], 10, "Acompte versé le 20/10/2026 : 400,00 €. Reste à payer : 849,90 €."),
    ("reçu dentiste.pdf", "Cabinet dentaire Morel", "3 place du Marché, 37000 Tours", "#0f766e", "simple", "R-0317", "17/03/2026", [("Détartrage complet", 28.92)], 0, "Réglé par carte."),
    ("cmd-55120.pdf", "Maison Orvane", "Électroménager<br>Commande n° 55120 du 28/08/2026", "#111827", "colonne", "FA-55120", "30/08/2026", [("Lave-linge Orvane 700", 432.50), ("Livraison à l'étage", 25.00)], 20, "Garantie deux ans, pièces et main-d'œuvre."),
    ("piece jointe.pdf", "Assurances du Vieux Port", "Multirisque habitation<br>Contrat n° 7710-B", "#1e3a8a", "simple", "AVE-7710", "02/01/2026", [("Cotisation annuelle 2026", 139.20), ("Taxes d'assurance", 24.80)], 0, "Avis d'échéance à régler avant le 31/01/2026."),
    ("eau.pdf", "Eaux de Loire", "Service public de l'eau<br>Relevé : 41 m³", "#0369a1", "bande", "2026-77120", "19/05/2026", [("Distribution de l'eau", 55.26), ("Collecte des eaux usées", 57.19)], 5.5, "Prix du litre : 0,0029 €."),
    ("loc.pdf", "Loca'Outils Tours Nord", "Location de matériel", "#a16207", "simple", "L-4471", "26/06/2026", [("Ponceuse à parquet, 2 jours", 49.17), ("Disques abrasifs", 12.50)], 20, "Caution rendue : 300,00 €."),
    ("doc_20260418.pdf", "Pépinières du Val", "Arbres et arbustes", "#3f6212", "classique", "PV-902", "18/04/2026", [("2 pommiers", 58.00), ("Terreau, 3 sacs", 24.00)], 10, "Livraison comprise."),
    ("facture (3).pdf", "Optique Moreau", "Opticien diplômé, 11 rue Nationale", "#7c2d92", "colonne", "OM-1207", "08/04/2026", [("Monture Lisière", 95.00), ("2 verres correcteurs", 118.00)], 20, "Part mutuelle déduite chez l'opticien : 0,00 €."),
    ("impression.pdf", "Clinique vétérinaire des Halles", "Animal : Plume, chatte européenne", "#be185d", "simple", "NH-551", "15/09/2026", [("Consultation", 35.00), ("Vaccin annuel", 45.42)], 20, "Réglé ce jour."),
    ("export-2026-07.pdf", "Ateliers du Cycle", "Réparation de vélos", "#0e7490", "classique", "AC-88", "06/07/2026", [("Révision complète", 54.17), ("Chaîne et cassette", 41.67)], 20, "Vélo prêt le 09/07/2026."),
    ("20261202.pdf", "Ramonage Coïc", "Certificat et facture de ramonage", "#44403c", "simple", "RC-1202", "02/12/2026", [("Ramonage du conduit gaz", 65.45)], 10, "Prochain passage conseillé : décembre 2027."),
]
QUOTES = [
    ("devis 1.pdf", "Toitures Marchand", "Couvreur zingueur à Tours", "#7f1d1d", "classique", "2026-88", "04/11/2026", [("Dépose des tuiles, 82 m²", 1450.00), ("Fourniture et pose de tuiles neuves", 6822.73)], 10, "Durée du chantier : 3 semaines.<br>Travaux garantis 10 ans.<br>Acompte à la commande : 30 %."),
    ("devis 2.pdf", "Couverture Loiseau", "Toitures et gouttières", "#1d4e89", "bande", "412", "07/11/2026", [("Fourniture et pose de tuiles, 82 m²", 6200.00), ("Échafaudage", 927.27)], 10, "Délai de réalisation : 12 jours.<br>Garantie : 10 ans.<br>Devis valable 2 mois."),
    ("devis 3.pdf", "Les Artisans du Toit", "2 quai Paul-Bert, 37100 Tours", "#3f6212", "colonne", "T-1093", "10/11/2026", [("Dépose et évacuation", 1330.00), ("Couverture en tuiles, 82 m²", 6320.00)], 10, "Prévoir 2 semaines de travaux.<br>Garantie : 12 ans.<br>Sans acompte."),
]
# What a landlord asks for, found in five papers with useless names.
HOME = [
    ("fiche.pdf", "BULLETIN DE PAIE", "Ateliers Morvan<br>12 rue des Forges, 37300 Joué-lès-Tours", [("Salariée", "Camille Aubert"), ("Emploi", "Assistante comptable"), ("Type de contrat", "CDI, temps plein"), ("Date d'entrée", "3 octobre 2022"), ("Période", "novembre 2026"), ("Salaire de base", "2 410,00 €"), ("Cotisations salariales", "498,00 €"), ("Net à payer", "1 912,00 €")]),
    ("avis2026.pdf", "AVIS D'IMPÔT 2026", "Impôt sur les revenus de 2025", [("Déclarante", "Camille Aubert"), ("Revenu fiscal de référence", "27 410 €"), ("Nombre de parts", "1"), ("Montant de l'impôt", "1 184 €")]),
    ("Copie de document.pdf", "CONTRAT DE LOCATION", "Logement vide", [("Bailleur", "M. Hervé Tassin"), ("Locataire", "Mme Camille Aubert"), ("Logement", "Appartement de 47 m², 3e étage, 8 rue du Port, 37000 Tours"), ("Date d'effet", "1er février 2023"), ("Loyer mensuel", "640 € hors charges"), ("Dépôt de garantie", "640 €")]),
    ("rib.pdf", "RELEVÉ D'IDENTITÉ BANCAIRE", "Banque du Littoral, agence de Tours", [("Titulaire", "Mme Camille Aubert"), ("IBAN", "FR76 0000 0000 0000 0000 0000 097"), ("BIC", "LITTFRPPXXX")]),
    ("attestation.pdf", "ATTESTATION D'ASSURANCE", "Assurances du Vieux Port", [("Assurée", "Camille Aubert, née le 14 mars 1991"), ("Contrat", "Multirisque habitation n° 7710-B"), ("Validité", "du 1er janvier au 31 décembre 2026")]),
]

STYLE = """@page{size:A4;margin:0}*{box-sizing:border-box}body{margin:0;font:13px/1.5 'Helvetica Neue',Arial;color:#222}
.p{width:210mm;height:296.5mm;padding:18mm;page-break-after:always;position:relative;overflow:hidden}h1{margin:0;font-size:25px;line-height:1.15}.s{color:#666}
.top{display:flex;justify-content:space-between;gap:20px;margin-bottom:13mm}.r{text-align:right}table{width:100%;border-collapse:collapse;margin-top:9mm}td,th{padding:9px 6px;border-bottom:1px solid #ddd;text-align:left}td:last-child,th:last-child{text-align:right;white-space:nowrap}
.t{margin:6mm 0 0 auto;width:78mm}.t td{border:0;padding:4px 6px}.t tr:last-child td{font-weight:700;font-size:17px;border-top:2px solid var(--c);padding-top:9px}.n{margin-top:12mm;color:#555}
.bande .top{background:var(--c);color:#fff;margin:-18mm -18mm 12mm;padding:14mm 18mm}.bande .s{color:#fffc}.colonne{padding-left:62mm}.colonne .side{position:absolute;inset:0 auto 0 0;width:50mm;background:var(--c);color:#fff;padding:18mm 7mm}.colonne .side .s{color:#fffc}.colonne h1{font-size:20px}
.classique h1{color:var(--c)}.classique .top{border-bottom:3px solid var(--c);padding-bottom:7mm}.simple h1{color:var(--c);font-family:Georgia,serif}.k td:first-child{color:#666;width:44%}.k td:last-child{text-align:left}"""


def page(kind, file, company, about, colour, layout, number, day, lines, tax, note):
    before = round(sum(price for _, price in lines), 2)
    vat = round(before * tax / 100, 2)
    whole = round(before + vat, 2)
    who = f'<b>{WHO[0]}</b><br>{WHO[1]}<br>{WHO[2]}'
    title = f'<b>{kind} n° {number}</b><br>{"Tours, le" if layout == "classique" else "Date :"} {long(day) if layout in ("classique", "colonne") else day}'
    rows = "".join(f"<tr><td>{escape(label)}</td><td>{euro(price)}</td></tr>" for label, price in lines)
    sums = (f"<tr><td>Total HT</td><td>{euro(before)}</td></tr><tr><td>TVA {str(tax).replace('.', ',')} %</td><td>{euro(vat)}</td></tr>" if tax else "") + f"<tr><td>{'Total TTC' if tax else 'Total à payer'}</td><td>{euro(whole)}</td></tr>"
    table = f'<table><tr><th>Désignation</th><th>{"Prix HT" if tax else "Prix"}</th></tr>{rows}</table><table class="t">{sums}</table><p class="n">{note}</p>'
    if layout == "colonne": body = f'<div class="side"><h1>{company}</h1><p class="s">{about}</p></div><div class="top"><div>{title}</div><div class="r">{who}</div></div>{table}'
    else: body = f'<div class="top"><div><h1>{company}</h1><div class="s">{about}</div></div><div class="r">{title}</div></div><div>{who}</div>{table}'
    return f'<div class="p {layout}" style="--c:{colour}">{body}</div>', whole


def paper(file, title, about, rows):
    return f'<div class="p classique" style="--c:#334155"><div class="top"><div><h1>{title}</h1><div class="s">{about}</div></div></div><table class="k">' + "".join(f"<tr><td>{escape(a)}</td><td>{escape(b)}</td></tr>" for a, b in rows) + "</table></div>"


def printed(folder, pages):
    """One run of Chrome for all of them, then a file a page."""
    folder.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as room:
        room = Path(room)
        (room / "all.html").write_text(f"<!doctype html><meta charset=utf-8><style>{STYLE}</style>" + "".join(html for _, html in pages), encoding="utf-8")
        subprocess.run([CHROME, "--headless", "--disable-gpu", f"--user-data-dir={room}/chrome", "--no-pdf-header-footer", f"--print-to-pdf={room}/all.pdf", f"file://{room}/all.html"], check=True, capture_output=True, timeout=60)
        subprocess.run(["pdfseparate", room / "all.pdf", f"{room}/%d.pdf"], check=True)
        for index, (name, _) in enumerate(pages): (folder / name).write_bytes((room / f"{index + 1}.pdf").read_bytes())


if __name__ == "__main__":
    out = Path(sys.argv[1])
    bills = [(row, *page("Facture", *row)) for row in BILLS]
    quotes = [(row, *page("Devis", *row)) for row in QUOTES]
    printed(out / "factures", [(row[0], html) for row, html, _ in bills])
    printed(out / "devis", [(row[0], html) for row, html, _ in quotes])
    printed(out / "dossier", [(row[0], paper(*row)) for row in HOME] + [("facture_elec.pdf", bills[5][1])])
    (out / "attendu.json").write_text(json.dumps({
        "papers": [{"file": f"factures/{row[0]}", "kind": "facture", "from": row[1], "date": row[6], "amount": whole} for row, _, whole in bills]
        + [{"file": f"dossier/{row[0]}", "kind": "autre", "from": "", "date": "", "amount": 0} for row in HOME] + [{"file": f"devis/{row[0]}", "kind": "devis", "from": row[1], "date": "", "amount": whole} for row, _, whole in quotes],
        "quotes": [], "total": round(sum(whole for *_, whole in bills), 2), "electricity": round(sum(whole for row, _, whole in bills if row[1] == VOLT[0]), 2),
    }, ensure_ascii=False, indent=1), encoding="utf-8")
    print(len(bills), "bills,", round(sum(whole for *_, whole in bills), 2), "€; electricity", round(sum(whole for row, _, whole in bills if row[1] == VOLT[0]), 2))
