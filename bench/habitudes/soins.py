"""Receipts, all made up, each laid out its own way, to try "regarde, je te
montre" on: the first is typed in by hand, Nacre does the rest.

    python3 bench/habitudes/soins.py DIR [frais | voiture | maison | garanties]    makes DIR/*.pdf, *.jpg and DIR.json

Without a word more: twelve receipts for care, to tune on. "frais": ten expenses
of a trip, other fields and another list, an exam. "voiture": eight bills of
garages, five fields, for a form that is on a page of its own. "maison": nine bills of a
home, with a reference, a second exam. "garanties": eleven things bought, with
other dates and other amounts beside the right ones, a third exam.
"""
import json, sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
from reportlab.lib.pagesizes import A5
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfgen import canvas

ARIAL, BOLD = "/System/Library/Fonts/Supplemental/Arial.ttf", "/System/Library/Fonts/Supplemental/Arial Bold.ttf"
pdfmetrics.registerFont(TTFont("A", ARIAL)); pdfmetrics.registerFont(TTFont("B", BOLD))

# file, who, date, paid, kind, lines (the first one is the letterhead)
PAPERS = [
    ("soin-01.pdf", "Cabinet du Parc", "12/03/2026", "26,50", "Médecin", ["Cabinet du Parc", "Dr Hélène Maurin, médecine générale", "8 allée du Parc, 37000 Tours", "", "Reçu du 12 mars 2026", "Patiente : Camille Aubert", "Consultation", "", "Montant réglé : 26,50 €", "Paiement par carte"]),
    ("soin-02.pdf", "Pharmacie des Halles", "02/04/2026", "18,74", "Pharmacie", ["Pharmacie des Halles", "3 place des Halles, 37000 Tours", "", "Ticket n° 40 118", "Le 2 avril 2026", "Ibuprofène 400 mg  4,30 €", "Sérum physiologique  5,94 €", "Pansements  8,50 €", "", "Montant réglé : 18,74 €"]),
    ("soin-03.pdf", "Cabinet dentaire Morel", "17/04/2026", "89,00", "Dentiste", ["Cabinet dentaire Morel", "Dr Luc Morel, chirurgien-dentiste", "", "Note d'honoraires n° 2026-311", "Date des soins : 17/04/2026", "Détartrage  43,38 €", "Radiographie panoramique  45,62 €", "Total : 89,00 €", "Réglé ce jour", "Prochain rendez-vous : 16 octobre 2026"]),
    ("IMG_2207.jpg", "Optique Lumen", "05/05/2026", "214,00", "Opticien", ["Optique Lumen", "21 rue Nationale, 37000 Tours", "Facture du 5 mai 2026", "Monture  95,00 €", "Deux verres  119,00 €", "Montant réglé : 214,00 €"]),
    ("soin-05.pdf", "Kiné Saint-Martin", "22/05/2026", "96,78", "Kinésithérapeute", ["Kiné Saint-Martin", "Paul Renard, masseur-kinésithérapeute", "", "Facture 88 du 22 mai 2026", "Six séances de rééducation à 16,13 €", "du 4 mai au 21 mai 2026", "", "Total réglé : 96,78 €"]),
    ("scan_0412.pdf", "Laboratoire Biolab", "09/06/2026", "31,20", "Laboratoire", ["Laboratoire Biolab", "Analyses médicales", "Prélèvement du 9 juin 2026", "Bilan sanguin complet", "Dossier 5512 087", "Part à votre charge", "31,20 €", "Merci de votre visite"]),
    ("soin-07.pdf", "Dr Inès Vidal", "26/06/2026", "60,00", "Médecin", ["Dr Inès Vidal", "Dermatologue", "14 quai de la Loire, 37000 Tours", "", "Tours, le 26 juin 2026", "Reçu de Mme Camille Aubert la somme de 60,00 €", "pour une consultation spécialisée", "", "Signature"]),
    ("pharmacie-juillet.pdf", "Pharmacie des Halles", "08/07/2026", "42,15", "Pharmacie", ["Pharmacie des Halles", "3 place des Halles, 37000 Tours", "", "Ticket n° 41 902", "Le 8 juillet 2026", "Crème solaire  16,90 €", "Antihistaminique  7,25 €", "Trousse de secours  18,00 €", "", "Montant réglé : 42,15 €"]),
    ("soin-09.pdf", "Cabinet dentaire Morel", "16/10/2026", "28,92", "Dentiste", ["Cabinet dentaire Morel", "Dr Luc Morel, chirurgien-dentiste", "", "Note d'honoraires n° 2026-587", "Date des soins : 16/10/2026", "Consultation et contrôle  28,92 €", "Total : 28,92 €", "Réglé ce jour"]),
    ("soin-10.pdf", "Cabinet du Parc", "04/11/2026", "30,00", "Médecin", ["Cabinet du Parc", "Dr Hélène Maurin, médecine générale", "8 allée du Parc, 37000 Tours", "", "Reçu du 4 novembre 2026", "Patiente : Camille Aubert", "Consultation et vaccin", "", "Montant réglé : 30,00 €", "Paiement par carte"]),
    # What cannot be entered is to be left, and said.
    ("ordonnance.pdf", None, None, None, None, ["Cabinet du Parc", "Dr Hélène Maurin, médecine générale", "", "Ordonnance", "Le 4 novembre 2026", "Mme Camille Aubert", "Paracétamol 1 g, trois fois par jour pendant cinq jours", "Repos"]),
    ("soin-12.pdf", "Optique Lumen", "28/11/2026", "39,90", "Opticien", ["Optique Lumen", "21 rue Nationale, 37000 Tours", "Facture n° L-2219", "Émise le 28 novembre 2026", "Lentilles, trois mois  34,90 €", "Solution d'entretien  5,00 €", "Montant réglé : 39,90 €"]),
]

TRIP = [
    ("billet-train.pdf", "Rail Atlantique", "03/02/2026", "64,00", "Transport", ["Rail Atlantique", "Billet électronique", "Nantes - Lyon Part-Dieu", "Mardi 3 février 2026, départ 7 h 12", "Voyageur : Camille Aubert", "Voiture 6, place 41", "", "Prix payé : 64,00 €"]),
    ("hotel.pdf", "Hôtel des Traboules", "05/02/2026", "178,40", "Hébergement", ["Hôtel des Traboules", "12 rue du Bœuf, 69005 Lyon", "", "Facture 7741", "Lyon, le 5 février 2026", "Deux nuits en chambre simple  170,00 €", "Taxe de séjour  8,40 €", "Total TTC : 178,40 €"]),
    ("midi.pdf", "Bouchon Colette", "03/02/2026", "23,50", "Repas", ["Bouchon Colette", "Table 9", "03/02/2026  13:04", "Menu du jour  19,50 €", "Café  2,20 €", "Eau  1,80 €", "TOTAL  23,50 €", "Merci et à bientôt"]),
    ("IMG_3310.jpg", "Taxi Rhône", "03/02/2026", "31,20", "Transport", ["Taxi Rhône", "Reçu de course", "Le 3 février 2026", "Gare - Vieux Lyon", "Prix de la course : 31,20 €", "Bon séjour"]),
    ("papeterie.pdf", "Papeterie Gerland", "04/02/2026", "12,85", "Fournitures", ["PAPETERIE GERLAND", "Ticket 0098", "4 février 2026", "Carnet A5  6,90 €", "Stylos, lot de 4  5,95 €", "Total TTC  12,85 €"]),
    ("diner.pdf", "Chez Marguerite", "04/02/2026", "41,00", "Repas", ["Chez Marguerite", "Cuisine lyonnaise", "Note du 04/02/2026", "1 quenelle  21,00 €", "1 tarte aux pralines  9,00 €", "1 verre de vin  11,00 €", "Total à payer : 41,00 €"]),
    ("mobile.pdf", "Ondeline Mobile", "10/02/2026", "9,99", "Téléphone", ["Ondeline Mobile", "Facture du 10 février 2026", "Ligne se terminant par 14", "Forfait 20 Go  9,99 €", "Montant prélevé le 18 février 2026 : 9,99 €"]),
    ("retour.pdf", "Cars du Forez", "05/02/2026", "27,00", "Transport", ["Cars du Forez", "Réservation JK82QP", "Lyon Perrache - Nantes", "Départ le jeudi 5 février 2026 à 18 h 30", "1 adulte", "Total TTC : 27,00 €"]),
    ("plan-salon.pdf", None, None, None, None, ["Salon du livre ancien", "Plan des allées", "Hall A : libraires", "Hall B : relieurs", "Vestiaire à l'entrée", "Ouvert de 9 h à 18 h"]),
    ("petit-dej.pdf", "Café de la Place", "05/02/2026", "8,60", "Repas", ["Café de la Place", "5 février 2026  08:12", "Croissant  1,60 €", "Chocolat chaud  4,00 €", "Jus d'orange  3,00 €", "Total TTC : 8,60 €"]),
]
CAR = [
    ("garage-2023.pdf", "Garage Perrin", "14/04/2023", "61240", "189,00", "Révision", ["Garage Perrin", "5 rue Haute, 35000 Rennes", "Facture F-1180 du 14 avril 2023", "Véhicule : AB-123-CD", "Kilométrage : 61 240 km", "Révision des 60 000 km", "Vidange et filtres", "Total TTC : 189,00 €"]),
    ("pneus.pdf", "Pneus du Canal", "09/11/2023", "67905", "312,80", "Pneus", ["Pneus du Canal", "Facture 23-4471", "Rennes, le 9 novembre 2023", "AB-123-CD, compteur 67 905 km", "4 pneus hiver 205/55 R16  276,00 €", "Montage et équilibrage  36,80 €", "Total TTC  312,80 €"]),
    ("controle.pdf", "Contrôle Auto Ouest", "22/03/2024", "71388", "78,00", "Contrôle technique", ["Contrôle Auto Ouest", "Centre agréé n° 035 214", "Procès-verbal du 22/03/2024", "Kilométrage relevé : 71 388 km", "Résultat : favorable", "Prochain contrôle avant le 21/03/2026", "Montant réglé : 78,00 €"]),
    ("IMG_1920.jpg", "Garage Perrin", "17/09/2024", "76020", "254,60", "Freins", ["Garage Perrin", "Facture du 17 septembre 2024", "Kilométrage : 76 020 km", "Plaquettes et disques avant", "Main d'oeuvre 1 h 30", "Total TTC : 254,60 €"]),
    ("carrosserie.pdf", "Carrosserie Le Bihan", "03/02/2025", "79415", "430,00", "Carrosserie", ["Carrosserie Le Bihan", "ZA des Landes, 35740 Pacé", "Facture 512", "Date : 03/02/2025", "Compteur : 79 415 km", "Redressage et peinture aile avant droite", "Total TTC : 430,00 €"]),
    ("revision-2025.pdf", "Garage Perrin", "12/06/2025", "82760", "214,50", "Révision", ["Garage Perrin", "5 rue Haute, 35000 Rennes", "Facture F-1642 du 12 juin 2025", "Véhicule : AB-123-CD", "Kilométrage : 82 760 km", "Révision des 80 000 km", "Vidange, filtres, bougies", "Total TTC : 214,50 €"]),
    ("assurance.pdf", None, None, None, None, None, ["Assurances du Large", "Attestation d'assurance automobile", "Véhicule AB-123-CD", "Valable du 1er janvier au 31 décembre 2025", "Garantie : tous risques"]),
    ("pneus-ete.pdf", "Pneus du Canal", "28/04/2026", "88130", "298,40", "Pneus", ["Pneus du Canal", "Facture 26-1093", "Rennes, le 28 avril 2026", "AB-123-CD, compteur 88 130 km", "4 pneus été 205/55 R16  262,00 €", "Montage et équilibrage  36,40 €", "Total TTC  298,40 €"]),
]
HOME = [
    ("elec-janvier.pdf", "Lumeo Énergie", "28/01/2026", "LE-7740-118", "84,17", "Énergie", ["Lumeo Énergie", "Votre facture d'électricité", "Référence : LE-7740-118", "Période du 25/11/2025 au 24/01/2026", "Consommation : 412 kWh", "À payer avant le 28 janvier 2026", "Montant à payer : 84,17 €"]),
    ("eau.pdf", "Eaux du Bocage", "15/02/2026", "2026-EB-0931", "61,20", "Eau", ["Eaux du Bocage", "Facture n° 2026-EB-0931", "Abonnement et consommation, 32 m3", "Date limite de paiement : 15/02/2026", "Net à payer : 61,20 €"]),
    ("box-fevrier.pdf", "Filéo", "05/02/2026", "F88120455", "29,99", "Internet", ["Filéo", "Fibre et téléphone fixe", "Facture F88120455", "Abonnement de février  29,99 €", "Prélèvement le 5 février 2026", "Total : 29,99 €"]),
    ("IMG_4410.jpg", "Mutuelle du Port", "01/03/2026", "HAB-55201", "212,40", "Assurance", ["Mutuelle du Port", "Assurance habitation", "Contrat HAB-55201", "Cotisation annuelle", "À régler avant le 1er mars 2026", "Montant : 212,40 €"]),
    ("charges-t1.pdf", "Syndic Belair", "10/01/2026", "LOT-14-T1", "318,00", "Copropriété", ["Syndic Belair", "Résidence Les Peupliers", "Appel de charges, 1er trimestre 2026", "Référence LOT-14-T1", "Exigible le 10/01/2026", "Somme due : 318,00 €"]),
    ("gaz.pdf", "Lumeo Énergie", "12/03/2026", "LG-2218-904", "143,65", "Énergie", ["Lumeo Énergie", "Votre facture de gaz", "Référence : LG-2218-904", "Relevé du compteur : 7 812 m3", "À payer avant le 12 mars 2026", "Montant à payer : 143,65 €"]),
    ("ramonage.pdf", "Atelier du Toit", "20/02/2026", "AT-309", "75,00", "Entretien", ["Atelier du Toit", "Ramonage du conduit de cheminée", "Facture AT-309", "Réglée le 20 février 2026", "Total TTC : 75,00 €"]),
    ("reglement-immeuble.pdf", None, None, None, None, None, ["Résidence Les Peupliers", "Règlement intérieur", "Les vélos se rangent au local du rez-de-chaussée.", "Le tri se fait dans la cour.", "Merci de fermer la porte après 22 heures."]),
    ("eau-ete.pdf", "Eaux du Bocage", "14/08/2026", "2026-EB-4417", "73,85", "Eau", ["Eaux du Bocage", "Facture n° 2026-EB-4417", "Abonnement et consommation, 41 m3", "Date limite de paiement : 14/08/2026", "Net à payer : 73,85 €"]),
]
BOUGHT = [
    ("lave-linge.pdf", "Maison Bertin", "14/02/2025", "MB-20418", "549,00", "Électroménager", ["Maison Bertin", "Électroménager et cuisine depuis 1974", "Facture MB-20418 du 14/02/2025", "Lave-linge 8 kg  519,00 €", "Livraison et mise en service  30,00 €", "Total TTC : 549,00 €", "Garantie deux ans, jusqu'au 14/02/2027"]),
    ("casque.pdf", "Sonorama", "03/12/2025", "S-77120", "129,90", "Image et son", ["SONORAMA", "Commande S-77120", "Passée le 3 décembre 2025", "Livrée le 6 décembre 2025", "Casque sans fil, noir", "Prix : 129,90 €", "Échange sous 30 jours"]),
    ("IMG_5102.jpg", "Jardiland Sud", "22/03/2025", "0418-2231", "189,00", "Jardin", ["Jardiland Sud", "Ticket 0418-2231", "22/03/2025  16:41", "Tondeuse à main  189,00 €", "Payé par carte  189,00 €", "Conservez ce ticket"]),
    ("ordinateur.pdf", "Atelier Pixel", "09/09/2024", "AP-3305", "1149,00", "Informatique", ["Atelier Pixel", "Vente et réparation d'ordinateurs", "Facture n° AP-3305", "Date : 9 septembre 2024", "Ordinateur portable 14 pouces  1 099,00 €", "Housse  50,00 €", "Net à payer : 1 149,00 €", "Acompte versé le 2 septembre 2024 : 200,00 €"]),
    ("canape.pdf", "Les Bois Clairs", "17/05/2025", "BC-0092", "890,00", "Meubles", ["Les Bois Clairs", "Bon de commande BC-0092", "Nantes, le 17 mai 2025", "Canapé trois places, tissu gris", "Livraison prévue semaine 27", "Montant total : 890,00 €", "Dont éco-participation : 12,50 €"]),
    ("perceuse.pdf", "Quincaillerie Morand", "28/06/2025", "F2506-311", "74,95", "Bricolage", ["Quincaillerie Morand", "18 rue du Port", "Facture F2506-311", "Le 28 juin 2025", "Perceuse visseuse 18 V  69,95 €", "Jeu de forets  5,00 €", "Total : 74,95 €"]),
    ("notice.pdf", None, None, None, None, None, ["Perceuse visseuse 18 V", "Notice d'utilisation", "Portez des lunettes de protection.", "Chargez la batterie avant la première utilisation.", "Ne pas exposer à la pluie."]),
    ("four.pdf", "Maison Bertin", "30/10/2025", "MB-22907", "412,00", "Électroménager", ["Maison Bertin", "Électroménager et cuisine depuis 1974", "Facture MB-22907 du 30/10/2025", "Four encastrable  437,00 €", "Remise fidélité  - 25,00 €", "Total TTC : 412,00 €", "Garantie deux ans, jusqu'au 30/10/2027"]),
    ("IMG_5167.jpg", "Télé Service", "11/01/2026", "TS-640", "359,00", "Image et son", ["Télé Service", "Facture TS-640", "Le 11 janvier 2026", "Téléviseur 43 pouces", "Reprise de l'ancien : offerte", "À payer : 359,00 €"]),
    ("clavier.pdf", "Atelier Pixel", "02/02/2026", "AP-4120", "64,50", "Informatique", ["Atelier Pixel", "Vente et réparation d'ordinateurs", "Facture n° AP-4120", "Date : 2 février 2026", "Clavier et souris sans fil", "Net à payer : 64,50 €"]),
    ("carte-fidelite.pdf", None, None, None, None, None, ["Les Bois Clairs", "Votre carte de fidélité", "Un point pour chaque euro dépensé", "Valable dans tous nos magasins", "Conditions à l'accueil"]),
]
FIELDS, LIST = ["Praticien ou commerce", "Date des soins", "Montant payé", "Type de soin"], ["Choisir", "Médecin", "Dentiste", "Pharmacie", "Opticien", "Laboratoire", "Kinésithérapeute"]
if sys.argv[2:] == ["frais"]: PAPERS, FIELDS, LIST = TRIP, ["Fournisseur", "Jour", "Total TTC", "Catégorie"], ["Sélectionner…", "Transport", "Repas", "Hébergement", "Fournitures", "Téléphone", "Autre"]
if sys.argv[2:] == ["maison"]: PAPERS, FIELDS, LIST = HOME, ["Émetteur", "Échéance", "Référence", "Montant", "Poste"], ["-- Poste --", "Énergie", "Eau", "Internet", "Assurance", "Copropriété", "Entretien", "Impôts"]
if sys.argv[2:] == ["garanties"]: PAPERS, FIELDS, LIST = BOUGHT, ["Magasin", "Date d'achat", "Numéro de facture", "Prix payé", "Rayon"], ["Choisissez", "Électroménager", "Image et son", "Informatique", "Jardin", "Meubles", "Bricolage"]
if sys.argv[2:] == ["voiture"]: PAPERS, FIELDS, LIST = CAR, ["Garage", "Date", "Kilométrage", "Montant", "Nature"], ["Choisir", "Révision", "Pneus", "Freins", "Carrosserie", "Contrôle technique"]

def pdf(path, lines):
    page = canvas.Canvas(str(path), pagesize=A5)
    y = A5[1] - 60
    for index, line in enumerate(lines):
        page.setFont("B" if index == 0 else "A", 17 if index == 0 else 11.5)
        page.drawString(44, y, line)
        y -= 30 if index == 0 else 21
    page.save()

def photo(path, lines):
    image = Image.new("RGB", (900, 1100), (247, 244, 238))
    draw = ImageDraw.Draw(image)
    for index, line in enumerate(lines): draw.text((80, 110 + index * 92), line, font=ImageFont.truetype(BOLD if index == 0 else ARIAL, 46 if index == 0 else 36), fill=(38, 36, 34))
    image.rotate(0.7, fillcolor=(228, 222, 210), expand=True).save(path, quality=86)

folder = Path(sys.argv[1]); folder.mkdir(parents=True, exist_ok=True)
for name, *_, lines in PAPERS: (photo if name.endswith(".jpg") else pdf)(folder / name, lines)
Path(str(folder).rstrip("/") + ".json").write_text(json.dumps(dict(fields=FIELDS, list=LIST, papers=[dict(file=f, values=v[:-1] if v[0] else None) for f, *v in PAPERS]), ensure_ascii=False, indent=1))
print(len(PAPERS), "papers in", folder)
