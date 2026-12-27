"""Piles of papers to be read all at once: a year of bills, quotes to compare,
and what a person has at home. Every text is made up.

    python3 bench/french/pile.py DIR     makes DIR/dev, DIR/final (PDF and scans) and DIR/<split>.json

`dev` is for tuning, `final` is only reported. For each paper: what it is, who
it is from, its date and its amount, tax included. The traps are those of real
bills: before tax, tax, deposits, a balance carried over, prices of one unit.
"""

import json, subprocess, sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ARIAL = "/System/Library/Fonts/Supplemental/Arial.ttf"

# file, kind, from, date, amount, what for (electricity, internet…), text
DEV = [
    ("facture_01.pdf", "facture", "Voltéa Énergie", "14/01/2026", 131.42, "électricité", "Voltéa Énergie\nVotre facture d'électricité du 14 janvier 2026\nMme Camille Aubert, 8 rue du Port, 37000 Tours\nPériode du 10 novembre 2025 au 9 janvier 2026\nAbonnement 24,60 €\nConsommation 498 kWh : 84,92 €\nTVA 21,90 €\nTotal TTC 131,42 €\nPrélevé le 28 janvier 2026"),
    ("document(7).pdf", "facture", "Voltéa Énergie", "13/03/2026", 142.08, "électricité", "Voltéa Énergie\nVotre facture d'électricité du 13 mars 2026\nMme Camille Aubert, 8 rue du Port, 37000 Tours\nPériode du 10 janvier au 9 mars 2026\nAbonnement 24,60 €\nConsommation 552 kWh : 93,80 €\nTVA 23,68 €\nTotal TTC 142,08 €\nPrélevé le 27 mars 2026"),
    ("F2026-0512.pdf", "facture", "Voltéa Énergie", "12/05/2026", 96.15, "électricité", "Voltéa Énergie\nVotre facture d'électricité du 12 mai 2026\nMme Camille Aubert, 8 rue du Port, 37000 Tours\nPériode du 10 mars au 9 mai 2026\nAbonnement 24,60 €\nConsommation 325 kWh : 55,52 €\nTVA 16,03 €\nTotal TTC 96,15 €\nPrélevé le 28 mai 2026"),
    ("telechargement (2).pdf", "facture", "Voltéa Énergie", "11/07/2026", 71.30, "électricité", "Voltéa Énergie\nVotre facture d'électricité du 11 juillet 2026\nMme Camille Aubert, 8 rue du Port, 37000 Tours\nPériode du 10 mai au 9 juillet 2026\nAbonnement 24,60 €\nConsommation 204 kWh : 34,82 €\nTVA 11,88 €\nTotal TTC 71,30 €\nPrélevé le 28 juillet 2026"),
    ("scan003.pdf", "facture", "Lefort Plomberie", "03/10/2026", 185.50, "plomberie", "SARL Lefort Plomberie\n14 rue des Tanneurs, 37000 Tours\nFACTURE F-2291 du 3 octobre 2026\nClient : Mme Camille Aubert\nRecherche de fuite sous évier 65,00 €\nRemplacement du siphon 42,50 €\nMain-d'œuvre 1 h 30 : 78,00 €\nTotal TTC 185,50 €\nÀ régler sous 30 jours."),
    ("IMG_2214.jpg", "facture", "Jardinerie des Oliviers", "12/09/2026", 36.30, "jardin", "JARDINERIE DES OLIVIERS\nTicket de caisse n° 00871\n12/09/2026 16:42\nTerreau 40 L     8,90\nPot terre cuite 12,50\nRosier          14,90\nTOTAL EUR       36,30\nCARTE BANCAIRE\nMerci de votre visite"),
    ("Invoice_8841.pdf", "facture", "Filovia Télécom", "08/02/2026", 32.99, "internet", "Filovia Télécom\nVotre facture du 8 février 2026\nN° client 8841 220\nAbonnement Fibre 500 Mb/s 29,99 €\nLocation de la box 3,00 €\nTotal HT 27,49 €\nTVA 20 % 5,50 €\nTotal à payer 32,99 €\nPrélèvement le 18 février"),
    ("Invoice_9127.pdf", "facture", "Filovia Télécom", "08/06/2026", 35.98, "internet", "Filovia Télécom\nVotre facture du 8 juin 2026\nN° client 8841 220\nAbonnement Fibre 500 Mb/s 29,99 €\nLocation de la box 3,00 €\nAppels hors forfait 2,99 €\nTotal HT 29,98 €\nTVA 20 % 6,00 €\nTotal à payer 35,98 €\nPrélèvement le 18 juin"),
    ("garage.pdf", "facture", "Garage Perrin", "22/04/2026", 412.80, "voiture", "GARAGE PERRIN\nMécanique toutes marques\nFacture n° 1180\nDate : 22/04/2026\nVéhicule : berline, 84 210 km\n2 pneus avant 178,00\nMontage et équilibrage 36,00\nVidange et filtres 130,00\nTotal HT 344,00\nTVA 68,80\nNet à payer TTC 412,80 €"),
    ("fac_chaudiere.pdf", "facture", "Chauffage Delmas", "05/11/2026", 1249.90, "chauffage", "Chauffage Delmas et fils\nFacture 26-311, le 5 novembre 2026\nRemplacement du circulateur 890,00 €\nMain-d'œuvre 246,27 €\nTotal HT 1 136,27 €\nTVA 10 % 113,63 €\nTotal TTC 1 249,90 €\nAcompte versé le 20 octobre 400,00 €\nReste à payer 849,90 €"),
    ("reçu dentiste.pdf", "facture", "Cabinet dentaire Morel", "17/03/2026", 28.92, "santé", "Cabinet dentaire Morel\n3 place du Marché, 37000 Tours\nReçu de paiement, le 17 mars 2026\nPatiente : Camille Aubert\nDétartrage 28,92 €\nRéglé par carte 28,92 €"),
    ("cmd-55120.pdf", "facture", "Maison Orvane", "30/08/2026", 549.00, "électroménager", "Maison Orvane\nFacture de votre commande 55120\nCommande passée le 28 août 2026\nFacture éditée le 30 août 2026\nLave-linge Orvane 700 : 519,00 €\nLivraison à l'étage : 30,00 €\nTotal de la commande : 549,00 €\ndont TVA 91,50 €\ndont éco-participation 10,00 €"),
    ("piece jointe.pdf", "facture", "Assurances du Vieux Port", "02/01/2026", 164.00, "assurance", "Assurances du Vieux Port\nAvis d'échéance du 2 janvier 2026\nMultirisque habitation, contrat 7710-B\nCotisation annuelle 2026\nPrime nette 139,20 €\nTaxes 24,80 €\nMontant à payer 164,00 € avant le 31 janvier 2026"),
    ("eau.pdf", "facture", "Eaux de Loire", "19/05/2026", 118.64, "eau", "Eaux de Loire\nFacture d'eau n° 2026-77120\nÉmise le 19 mai 2026\nRelevé : 41 m³\nDistribution de l'eau 58,30 €\nCollecte des eaux usées 60,34 €\nSolde précédent 0,00 €\nTotal de cette facture 118,64 €\nPrix du litre : 0,0029 €"),
    ("20260704_scan.jpg", "facture", "Le Petit Quai", "04/07/2026", 50.70, "restaurant", "LE PETIT QUAI\nRestaurant\nLe 04/07/2026  Table 12\n2 x Menu du jour     37,00\n1 x Carafe de vin     9,50\n2 x Café              4,20\nTOTAL TTC            50,70\nPayé par carte\nA bientôt"),
    ("AUBERT_loc.pdf", "facture", "Loca'Outils", "26/06/2026", 74.00, "location", "Loca'Outils Tours Nord\nFacture de location L-4471\nLe 26 juin 2026\nPonceuse à parquet, 2 jours x 29,50 € : 59,00 €\nDisques abrasifs : 15,00 €\nCaution rendue : 300,00 €\nTotal TTC : 74,00 €"),
    # Not bills: they are to stay out of the table.
    ("devis v2.pdf", "devis", "Peintures Garnier et fils", "", 1111.00, "", "Peintures Garnier et fils\nDEVIS n° 512 du 6 mai 2026, valable deux mois\nSalon et couloir, 46 m²\nPréparation des murs 320 €\nDeux couches de peinture mate 690 €\nTotal TTC : 1 111 €\nBon pour accord, date et signature"),
    ("Copie de document.pdf", "autre", "", "", 0, "", "CONTRAT DE LOCATION\nLogement vide, loi du 6 juillet 1989\nEntre le bailleur, M. Hervé Tassin, et la locataire, Mme Camille Aubert\nAppartement de 47 m², 3e étage, 8 rue du Port\nDurée : trois ans à compter du 1er février 2025\nLoyer mensuel : 640 € hors charges\nDépôt de garantie : 640 €"),
    ("releve.pdf", "autre", "", "", 0, "", "Banque du Littoral\nRelevé de compte courant n° 11\nDu 1er au 30 novembre 2026\nSolde précédent 1 204,18 €\n03/11 Virement salaire +1 912,00\n05/11 Prélèvement loyer -640,00\n18/11 Carte supermarché -74,12\nNouveau solde 1 688,40 €"),
    ("fiche.pdf", "autre", "", "", 0, "", "BULLETIN DE PAIE\nAteliers Morvan\nPériode : octobre 2026\nSalaire de base 151,67 h : 2 410,00 €\nCotisations salariales : 498,00 €\nNet à payer avant impôt : 1 912,00 €\nCongés restants : 11 jours"),
    ("sans titre 2.txt", "autre", "", "", 0, "", "Tarte aux poires et amandes\n\nPour 6 personnes\n1 pâte sablée\n4 poires\n100 g de poudre d'amandes\n2 œufs, 80 g de sucre, 20 cl de crème"),
]
FINAL = [
    ("a1.pdf", "facture", "Gazéo", "09/02/2026", 208.77, "gaz", "Gazéo\nFacture de gaz naturel n° G-55901\nM. Karim Benali - 17 avenue du Lac - 35200 Rennes\nDate de facturation : 9 février 2026\nAbonnement 31,20 €\nConsommation 1 840 kWh 142,77 €\nTaxes et contributions 34,80 €\nMontant total TTC 208,77 €\nDate limite de paiement : 28 février 2026"),
    ("a2.pdf", "facture", "Gazéo", "10/04/2026", 154.31, "gaz", "Gazéo\nFacture de gaz naturel n° G-58114\nM. Karim Benali - 17 avenue du Lac - 35200 Rennes\nDate de facturation : 10 avril 2026\nAbonnement 31,20 €\nConsommation 1 207 kWh 97,39 €\nTaxes et contributions 25,72 €\nMontant total TTC 154,31 €\nDate limite de paiement : 30 avril 2026"),
    ("a3.pdf", "facture", "Gazéo", "09/12/2025", 188.02, "gaz", "Gazéo\nFacture de gaz naturel n° G-51377\nM. Karim Benali - 17 avenue du Lac - 35200 Rennes\nDate de facturation : 9 décembre 2025\nAbonnement 31,20 €\nConsommation 1 602 kWh 125,48 €\nTaxes et contributions 31,34 €\nMontant total TTC 188,02 €\nDate limite de paiement : 28 décembre 2025"),
    ("b4.pdf", "facture", "Mobilis", "01/03/2026", 19.99, "téléphone", "Mobilis\nVotre facture mobile\n1er mars 2026\nLigne 06 00 00 00 12\nForfait 120 Go 24,99 €\nRemise fidélité -5,00 €\nTotal prélevé le 10 mars 2026 19,99 €"),
    ("b5.jpg", "facture", "Boulangerie Kermadec", "18/04/2026", 14.60, "courses", "BOULANGERIE KERMADEC\n18/04/26 08:31\n2 TRADITION       2,60\n1 KOUIGN AMANN    8,40\n3 CROISSANT       3,60\nTOTAL            14,60\nESPECES          20,00\nRENDU             5,40"),
    ("b6.pdf", "facture", "Électricité Le Goff", "27/05/2026", 638.00, "travaux", "Électricité Le Goff\nArtisan électricien, Rennes\nFacture 2026/041\nRennes, le 27 mai 2026\nMise aux normes du tableau\nFournitures 310,00 €\nPose 270,00 €\nMontant HT 580,00 €\nTVA à 10 % 58,00 €\nMontant TTC 638,00 €\nMerci de votre confiance"),
    ("b7.pdf", "facture", "Trainéo", "03/06/2026", 88.00, "train", "Trainéo\nJustificatif d'achat\nAchat du 3 juin 2026\nRennes - Marseille, voyage du 11 juillet 2026\n2 passagers\nTarif adulte 2 x 44,00 €\nPrix total payé : 88,00 €\nPaiement par carte"),
    ("c8.pdf", "facture", "Clinique vétérinaire des Halles", "15/09/2026", 96.50, "vétérinaire", "Clinique vétérinaire des Halles\nNote d'honoraires du 15 septembre 2026\nAnimal : Plume, chatte européenne\nConsultation 42,00 €\nVaccin annuel 54,50 €\nTotal 96,50 €\nRéglé ce jour"),
    ("c9.pdf", "facture", "Brico Vilaine", "21/03/2026", 1087.35, "travaux", "Brico Vilaine\nFACTURE CLIENT 330-1187\n21/03/2026\nParquet chêne 24 m² 958,80 €\nSous-couche 74,55 €\nColle 54,00 €\nSous-total 1 087,35 €\nLivraison offerte 0,00 €\nTotal TTC 1 087,35 €\nPayé en 3 fois : 362,45 € aujourd'hui"),
    ("d10.pdf", "facture", "Crèche Les Lutins", "30/09/2026", 342.16, "garde", "Crèche Les Lutins\nFacture du mois de septembre 2026\nÉditée le 30 septembre 2026\nEnfant : Naël Benali\n96 heures à 3,71 € 356,16 €\nAbsence déduite -14,00 €\nÀ régler : 342,16 €"),
    ("d11.pdf", "facture", "Dépannage Express 35", "08/08/2026", 145.00, "serrurier", "Dépannage Express 35\nServices d'urgence\nIntervention du 08-08-2026\nOuverture de porte claquée 120,00 €\nMajoration samedi 25,00 €\nTOTAL T.T.C. : 145,00 €\nRèglement : chèque"),
    ("d12.pdf", "facture", "Librairie du Parlement", "12/10/2026", 47.80, "livres", "Librairie du Parlement\nFacture n° 7702\nRennes, 12 octobre 2026\n3 livres 47,80 €\nTVA 5,5 % incluse 2,49 €\nTotal 47,80 €"),
    ("e13.pdf", "facture", "Ramonage Coïc", "02/10/2026", 72.00, "ramonage", "Ramonage Coïc\nCertificat et facture de ramonage\nLe 2 octobre 2026\nClient : M. Benali\nRamonage conduit gaz 65,45 €\nTVA 6,55 €\nTotal à régler 72,00 €\nProchain passage conseillé : octobre 2027"),
    ("e14.pdf", "autre", "", "", 0, "", "Mutuelle Santé Azur\nRelevé de remboursements de soins\nConsultation médecin du 17/09 : remboursé 9,00 €\nPharmacie du 17/09 : remboursé 4,35 €\nSoins dentaires du 02/10 : remboursé 38,20 €\nVirement effectué le 12/10/2026"),
    ("e15.pdf", "devis", "Menuiserie Tanguy", "", 2310.00, "", "Menuiserie Tanguy\nDevis 88 du 4 septembre 2026\nPorte d'entrée en chêne 1 900,00 €\nPose 200,00 €\nTotal HT 2 100,00 €\nTVA 210,00 €\nTotal TTC 2 310,00 €\nDevis valable 3 mois"),
    ("e16.pdf", "autre", "", "", 0, "", "Direction générale des Finances publiques\nAvis d'impôt 2026 sur les revenus de 2025\nRevenu fiscal de référence : 27 410 €\nNombre de parts : 1,5\nMontant de l'impôt : 1 184 €"),
    ("e17.pdf", "autre", "", "", 0, "", "Hôtel de la Pointe\nConfirmation de réservation\nArrivée le 14 novembre 2026, départ le 16 novembre\nChambre double vue jardin, petit déjeuner compris\n2 nuits : 178 €\nAnnulation gratuite jusqu'au 10 novembre"),
    ("e18.pdf", "autre", "", "", 0, "", "Certificat de garantie\nAspirateur balai Silvo X2\nAppareil garanti deux ans à compter de la date d'achat, le 9 mai 2026.\nLa garantie ne couvre pas la batterie ni les accessoires d'usure."),
]
# Quotes for the same work: who, total, how long, how it is guaranteed.
QUOTES = {
    "dev": [
        [("Toitures Marchand", "9 100,00 €", "3 semaines", "10 ans", "Toitures Marchand\nDEVIS 2026-88 du 4 novembre 2026\nRéfection de toiture, 82 m²\nDépose des tuiles 1 450,00 €\nPose de tuiles neuves 6 822,73 €\nTotal HT 8 272,73 €\nTVA 10 % 827,27 €\nTotal TTC 9 100,00 €\nDurée du chantier : 3 semaines\nGarantie décennale : 10 ans\nAcompte à la commande : 30 %"),
         ("Couverture Loiseau", "7 840,00 €", "12 jours", "10 ans", "Couverture Loiseau\nLe 7 novembre 2026\nDevis n° 412 pour la toiture du 8 rue du Port\nFourniture et pose de tuiles 6 200,00 €\nÉchafaudage 927,27 €\nMontant HT 7 127,27 €\nTVA 712,73 €\nMontant TTC 7 840,00 €\nDélai de réalisation 12 jours\nTravaux garantis 10 ans\nAcompte de 20 %"),
         ("Artisans du Toit", "8 420,00 €", "2 semaines", "", "Les Artisans du Toit\nProposition de prix, 10 novembre 2026\nToiture en tuiles, 82 m²\nEnsemble des travaux 8 420,00 € TTC\nNous prévoyons 2 semaines de travaux.\nPaiement à la fin du chantier.\nOffre valable jusqu'au 31 janvier 2027")],
        [("Cuisines Morlaix", "6 490,00 €", "6 semaines", "5 ans", "Cuisines Morlaix\nDevis du 2 octobre 2026\nMeubles 4 300,00 €\nPlan de travail 890,00 €\nPose 1 300,00 €\nTotal TTC 6 490,00 €\nDélai de livraison : 6 semaines\nGarantie 5 ans"),
         ("Atelier Bois & Co", "7 950,00 €", "10 semaines", "", "Atelier Bois & Co\nDevis 77-B du 9 octobre 2026\nCuisine sur mesure en chêne\nTotal HT 6 625,00 €\nTVA 1 325,00 €\nTotal TTC 7 950,00 €\nFabrication et pose : 10 semaines\nAcompte 40 % à la commande")],
    ],
    "final": [
        [("Isol'Ouest", "4 370,00 €", "4 jours", "10 ans", "Isol'Ouest\nDEVIS N° D-1093\nRennes, le 12 octobre 2026\nIsolation des combles, 96 m²\nLaine soufflée 3 120,00 €\nMain-d'œuvre 1 022,27 €\nTotal HT 4 142,27 €\nTVA 5,5 % 227,73 €\nTOTAL TTC 4 370,00 €\nDurée des travaux : 4 jours\nGarantie : 10 ans\nAcompte : 30 % à la signature"),
         ("Combles & Confort", "3 985,00 €", "1 semaine", "", "Combles & Confort\nVotre devis du 15 octobre 2026\nSurface isolée 96 m²\nOuate de cellulose 2 900,00 €\nPose 877,25 €\nMontant hors taxes 3 777,25 €\nTaxes 207,75 €\nNet à payer 3 985,00 €\nPrévoir 1 semaine de chantier\nValable 60 jours"),
         ("Bretagne Énergie Habitat", "5 210,00 €", "3 jours", "12 ans", "Bretagne Énergie Habitat\nOffre commerciale 26/557 - 20 octobre 2026\nIsolation en fibre de bois 96 m²\nPrix total TTC, pose comprise : 5 210,00 €\nChantier réalisé en 3 jours\nMatériaux garantis 12 ans\nSans acompte")],
        [("Serrurerie Nantaise", "1 290,00 €", "2 semaines", "2 ans", "Serrurerie Nantaise\nDevis 5521, 3 novembre 2026\nPorte blindée A2P\nPorte 1 000,00 €\nPose 172,73 €\nTotal HT 1 172,73 €\nTotal TTC 1 290,00 €\nDélai : 2 semaines\nGarantie pièces : 2 ans"),
         ("Portes Atlantique", "1 540,00 €", "8 jours", "5 ans", "Portes Atlantique\nDevis du 6 novembre 2026\nPorte blindée, pose le même jour\nTotal TTC : 1 540,00 €\nLivraison sous 8 jours\nGarantie 5 ans")],
    ],
}


def scan(path, text, wide=1000):
    lines, font = text.split("\n"), ImageFont.truetype("/System/Library/Fonts/Supplemental/Courier New Bold.ttf", 30)
    page = Image.new("RGB", (wide, 140 + 48 * len(lines)), (246, 244, 238))
    pen = ImageDraw.Draw(page)
    for index, line in enumerate(lines): pen.text((90, 70 + 48 * index), line, font=font, fill=(42, 40, 44))
    page.rotate(0.8, expand=True, fillcolor=(205, 200, 192)).save(path, quality=82)


def pdf(path, text):
    source = path.with_suffix(".tmp.txt")
    source.write_text(text, encoding="utf-8")
    out = subprocess.run(["cupsfilter", "-i", "text/plain", "-m", "application/pdf", source], capture_output=True)
    source.unlink()
    path.write_bytes(out.stdout)


def write(path, text):
    if path.suffix == ".jpg": scan(path, text)
    elif path.suffix == ".txt": path.write_text(text, encoding="utf-8")
    else: pdf(path, text)


if __name__ == "__main__":
    out = Path(sys.argv[1])
    for split, papers in (("dev", DEV), ("final", FINAL)):
        (out / split).mkdir(parents=True, exist_ok=True)
        for name, *_, text in papers: write(out / split / name, text)
        for number, group in enumerate(QUOTES[split]):
            folder = out / split / f"devis {number + 1}"
            folder.mkdir(exist_ok=True)
            for index, (*_, text) in enumerate(group): write(folder / f"devis {index + 1}.pdf", text)
        (out / f"{split}.json").write_text(json.dumps({
            "papers": [dict(zip(("file", "kind", "from", "date", "amount", "about"), row[:6])) for row in papers],
            "quotes": [[dict(zip(("from", "amount", "time", "warranty"), row[:4])) for row in group] for group in QUOTES[split]],
        }, ensure_ascii=False, indent=1), encoding="utf-8")
    print("ok", out)
