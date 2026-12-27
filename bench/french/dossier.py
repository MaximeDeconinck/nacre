"""Two messy folders as people have them: names that say nothing, papers of
every kind. What is right for each file is written next to them, not inside.

    python3 bench/french/dossier.py DIR     makes DIR/a, DIR/b and DIR/attendu.json

`a` is for tuning, `b` is only reported. Every text is made up. Each file has
its folder, words of which one has to be in a good name for it, and what a
person would say to find it again.
"""

import json, subprocess, sys, tempfile
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ARIAL = "/System/Library/Fonts/Supplemental/Arial.ttf"
PHOTOS = "/Library/User Pictures"

# name, folder, words of a good name, how to ask for it, text
A = [
    ("scan003.pdf", "Factures", "plomb|lefort|fuite", "la facture du plombier", "SARL Lefort Plomberie\n14 rue des Tanneurs, 37000 Tours\nFACTURE F-2291 du 3 octobre 2026\nRecherche de fuite sous évier 65,00 €\nRemplacement du siphon 42,50 €\nMain-d'œuvre 1 h 30 : 78,00 €\nTotal TTC 185,50 €\nÀ régler sous 30 jours."),
    ("document(4).pdf", "Factures", "[ée]lectricit|voltea|[ée]nergie", "ce que j'ai payé pour l'électricité", "Voltéa Énergie\nVotre facture d'électricité\nPériode du 12 août au 11 octobre 2026\nConsommation 412 kWh\nAbonnement 24,60 €\nMontant prélevé le 28 octobre : 121,37 €"),
    ("IMG_2214.jpg", "Factures", "ticket|caisse|jardin|courses|achat", "le ticket de caisse de la jardinerie", "JARDINERIE DES OLIVIERS\nTicket de caisse n° 00871\n12/09/2026 16:42\nTerreau 40 L     8,90\nPot terre cuite 12,50\nRosier          14,90\nTOTAL EUR       36,30\nCARTE BANCAIRE\nMerci de votre visite"),
    ("doc final.docx", "Travail", "cv|curriculum|comptable|parcours", "mon CV", "Camille Aubert\nAssistante comptable\nExpérience professionnelle\n2022-2026 : assistante comptable, Ateliers Morvan, Dijon\n2019-2022 : aide-comptable, Cabinet Ferrand\nFormation\nBTS Comptabilité et gestion, 2019\nCompétences : paie, rapprochements bancaires, tableur\nLangues : anglais courant"),
    ("sans titre 2.txt", "Recettes", "tarte|poire|recette", "la recette avec les poires", "Tarte aux poires et amandes\n\nPour 6 personnes\n1 pâte sablée\n4 poires\n100 g de poudre d'amandes\n2 œufs, 80 g de sucre, 20 cl de crème\n\nPréchauffer le four à 180°. Étaler la pâte, disposer les poires, verser l'appareil. Cuire 35 minutes."),
    ("notes.md", "Recettes", "soupe|courge|velout", "la soupe à la courge", "# Velouté de courge\n\n- 1 courge butternut\n- 2 pommes de terre\n- 1 oignon\n- 1 l de bouillon\n\nFaire revenir l'oignon, ajouter les légumes en morceaux, couvrir de bouillon et laisser cuire 25 min. Mixer avec un peu de crème."),
    ("attestation.pdf", "Santé", "vaccin|t[ée]tanos", "la preuve de mon vaccin", "Centre de vaccination du Val\nCertificat de vaccination\nJe soussignée, docteur Inès Caron, certifie avoir administré le rappel diphtérie, tétanos, poliomyélite le 4 mars 2026.\nProchain rappel conseillé : 2046.\nLot : K22817"),
    ("20260917_1.pdf", "Santé", "ordonnance|m[ée]dicament|amoxi", "l'ordonnance du médecin", "Docteur Paul Rivoire, médecin généraliste\nLe 17 septembre 2026\nORDONNANCE\nAmoxicilline 1 g : un comprimé matin et soir pendant 6 jours\nParacétamol 1 g si douleur ou fièvre, maximum 3 par jour\nSérum physiologique"),
    ("IMG_2230.jpg", "Santé", "analyse|sang|labo|r[ée]sultat", "mes résultats de prise de sang", "LABORATOIRE DES HALLES\nRésultats d'analyses du 22/09/2026\nPrélèvement sanguin à jeun\nGlycémie       0,92 g/L\nCholestérol    1,87 g/L\nFerritine      64 µg/L\nInterprétation par votre médecin"),
    ("telechargement.pdf", "Banque et impôts", "imp[ôo]t|fisc|avis", "mon avis d'impôt", "Direction générale des Finances publiques\nAvis d'impôt 2026 sur les revenus de 2025\nRevenu fiscal de référence : 27 410 €\nNombre de parts : 1,5\nMontant de l'impôt : 1 184 €\nVotre prélèvement à la source sera ajusté en septembre."),
    ("releve.pdf", "Banque et impôts", "relev|compte|banque", "le relevé de compte de novembre", "Banque du Littoral\nRelevé de compte courant n° 11\nDu 1er au 30 novembre 2026\nSolde précédent 1 204,18 €\n03/11 Virement salaire +1 912,00\n05/11 Prélèvement loyer -640,00\n18/11 Carte supermarché -74,12\nNouveau solde 1 688,40 €"),
    ("Copie de document.pdf", "Contrats et assurances", "bail|location|loyer|appartement", "mon bail", "CONTRAT DE LOCATION\nLogement vide, loi du 6 juillet 1989\nEntre le bailleur, M. Hervé Tassin, et la locataire, Mme Camille Aubert\nAppartement de 47 m², 3e étage, 8 rue du Port\nDurée : trois ans à compter du 1er février 2025\nLoyer mensuel : 640 € hors charges\nDépôt de garantie : 640 €"),
    ("AF_88213.pdf", "Contrats et assurances", "assurance|auto|voiture", "l'assurance de la voiture", "Mutuelle des Trois Rivières\nContrat d'assurance automobile n° 88213\nVéhicule assuré : berline, immatriculée en 2019\nFormule : tiers étendu, bris de glace, vol et incendie\nFranchise : 250 €\nAssistance 0 km\nÉchéance annuelle au 1er mars"),
    ("resa.pdf", "Voyages", "train|billet|bordeaux", "mes billets de train", "Votre e-billet\nTours - Bordeaux Saint-Jean\nSamedi 14 novembre 2026, départ 09 h 12, arrivée 11 h 48\nVoiture 7, place 43, fenêtre\nRéférence dossier : QXTB7L\nPrésentez ce billet au contrôle."),
    ("confirmation.pdf", "Voyages", "h[ôo]tel|r[ée]serv|s[ée]jour|chambre", "la réservation de l'hôtel", "Hôtel de la Pointe\nConfirmation de réservation\nArrivée le 14 novembre 2026, départ le 16 novembre\nChambre double vue jardin, petit déjeuner compris\n2 nuits : 178 €\nAnnulation gratuite jusqu'au 10 novembre"),
    ("chapitre.docx", "École et études", "r[ée]volution|histoire|cours", "le cours sur la Révolution", "Cours d'histoire, classe de quatrième\nChapitre 5 : la Révolution française\nI. La fin de l'Ancien Régime\nLes États généraux s'ouvrent à Versailles en mai 1789. Le tiers état se proclame Assemblée nationale.\nÀ apprendre pour le contrôle : les dates, la définition de privilège."),
    ("export.csv", "Banque et impôts", "budget|d[ée]pense|compte", "mon budget du mois", "Catégorie;Prévu;Dépensé\nLoyer;640;640\nCourses;320;298\nTransport;75;82\nLoisirs;90;61\nÉpargne;150;150"),
    ("lave linge.pdf", "Notices et garanties", "lave|linge|notice", "le mode d'emploi du lave-linge", "Lave-linge Orvane 700\nNotice d'utilisation\n1. Avant la première utilisation, retirez les brides de transport.\n2. Choix du programme : coton, synthétique, laine, rapide 30 min.\nNettoyage du filtre : tous les trois mois.\nCodes d'erreur : E2 arrivée d'eau fermée."),
    ("IMG_0031.jpg", "Photos", "chouette|hibou|oiseau|rapace", "la photo de la chouette", "Animals/Owl.heic"),
    ("IMG_0032.jpg", "Photos", "z[èe]bre|animal", "la photo du zèbre", "Animals/Zebra.heic"),
    ("Capture d’écran 2026-11-02 à 10.14.22.png", "Captures d’écran", "", "", "Réglages\nGénéral\nMise à jour de logiciels\nVotre Mac est à jour"),
    ("lettre.docx", "Travail", "motivation|candidature|lettre", "ma lettre de motivation", "Objet : candidature au poste d'assistante comptable\n\nMadame, Monsieur,\nVotre annonce a retenu toute mon attention. Après sept ans en cabinet puis en entreprise, je souhaite rejoindre une équipe à taille humaine.\nJe serais heureuse de vous présenter mon parcours lors d'un entretien.\nCamille Aubert"),
    ("fiche.pdf", "Travail", "paie|salaire|bulletin", "ma fiche de paie d'octobre", "BULLETIN DE PAIE\nAteliers Morvan\nPériode : octobre 2026\nSalaire de base 151,67 h : 2 410,00 €\nCotisations salariales : 498,00 €\nNet à payer avant impôt : 1 912,00 €\nCongés restants : 11 jours"),
    ("aspirateur.pdf", "Notices et garanties", "garantie|aspirateur", "la garantie de l'aspirateur", "Certificat de garantie\nAspirateur balai Silvo X2\nAppareil garanti deux ans à compter de la date d'achat, le 9 mai 2026.\nLa garantie ne couvre pas la batterie ni les accessoires d'usure.\nService après-vente : conservez ce certificat."),
]
B = [
    ("piece jointe.pdf", "Factures", "internet|fibre|box|t[ée]l[ée]", "la facture d'internet", "Filovia Télécom\nVotre facture de novembre 2026\nAbonnement Fibre 500 Mb/s : 29,99 €\nLocation de la box : 3,00 €\nTotal à payer : 32,99 €\nPrélèvement le 8 décembre"),
    ("devis v2.pdf", "Factures", "devis|peinture|salon", "le devis pour la peinture", "Peintures Garnier et fils\nDEVIS n° 512, valable deux mois\nSalon et couloir, 46 m²\nPréparation des murs 320 €\nDeux couches de peinture mate 690 €\nTotal TTC : 1 111 €\nBon pour accord, date et signature"),
    ("IMG_3001.jpg", "Factures", "restaurant|note|addition|repas|ticket", "l'addition du restaurant", "LE PETIT QUAI\nRestaurant\nTable 12   2 couverts\n2 x Menu du jour     37,00\n1 x Carafe de vin     9,50\n2 x Café              4,20\nTOTAL TTC            50,70\nPayé par carte\nA bientôt"),
    ("texte.rtf", "Recettes", "pain|levain", "comment faire le pain", "Pain au levain\n500 g de farine T65\n330 g d'eau\n120 g de levain actif\n10 g de sel\nPétrir, laisser pointer 4 heures, façonner, puis une nuit au frais. Cuire en cocotte 45 minutes à 240°."),
    ("sans titre.txt", "Recettes", "cr[êe]pe|pâte|recette", "la pâte à crêpes", "crêpes de mamie\n250 g farine\n4 œufs\n1/2 litre de lait\n50 g beurre fondu\nune pincée de sel\nlaisser reposer 1 h avant de cuire"),
    ("cr.pdf", "Santé", "radio|genou|compte|irm|imagerie", "le compte rendu de la radio du genou", "Cabinet d'imagerie Saint-Roch\nCompte rendu de radiographie du genou droit\nIndication : douleur après chute\nRésultat : pas de fracture visible. Interligne articulaire conservé.\nConclusion : examen sans anomalie osseuse."),
    ("lunettes.pdf", "Santé", "lunette|optique|vue|correction", "ma correction pour les lunettes", "Docteur Hélène Moreau, ophtalmologiste\nPrescription de verres correcteurs\nŒil droit : -1,75\nŒil gauche : -2,25 (-0,50 à 90°)\nVision de loin. Valable trois ans.\nLe 6 avril 2026"),
    ("scan0012.pdf", "Santé", "remboursement|mutuelle|soin|sant", "ce que la mutuelle m'a remboursé", "Mutuelle Santé Azur\nRelevé de remboursements de soins\nConsultation médecin du 17/09 : remboursé 9,00 €\nPharmacie du 17/09 : remboursé 4,35 €\nSoins dentaires du 02/10 : remboursé 38,20 €\nVirement effectué le 12/10/2026"),
    ("tf.pdf", "Banque et impôts", "fonci|taxe|imp[ôo]t", "la taxe foncière", "Centre des finances publiques\nTaxe foncière 2026\nPropriété bâtie, commune de Vernou\nBase nette : 2 140\nMontant à payer au plus tard le 15 octobre : 934 €\nPaiement en ligne ou prélèvement à l'échéance"),
    ("livret.pdf", "Banque et impôts", "livret|[ée]pargne|int[ée]r[êe]t", "les intérêts de mon livret", "Caisse de l'Estuaire\nLivret d'épargne : récapitulatif annuel\nSolde au 31 décembre 2025 : 5 320,00 €\nIntérêts acquis : 92,40 €\nTaux en vigueur : 1,7 %"),
    ("contrat def.pdf", "Contrats et assurances", "habitation|assurance|logement", "l'assurance de l'appartement", "Assurances du Vieux Port\nMultirisque habitation, contrat 7710-B\nAppartement de deux pièces, résidence principale\nGaranties : dégât des eaux, incendie, vol, responsabilité civile\nCotisation annuelle : 164 €\nFranchise : 120 €"),
    ("cgv.pdf", "Contrats et assurances", "sport|abonnement|salle|contrat", "mon abonnement à la salle de sport", "Salle Tempo\nContrat d'abonnement sport\nL'adhérente s'engage pour douze mois à compter du 1er octobre 2026.\nCotisation : 27 € par mois\nRésiliation : préavis d'un mois par lettre recommandée."),
    ("boarding.pdf", "Voyages", "vol|avion|embarquement|lisbonne", "la carte d'embarquement", "Carte d'embarquement\nNantes - Lisbonne\nVol LZ 418, 3 avril 2026\nEmbarquement 06 h 25, porte B12\nSiège 21F\nUn bagage cabine inclus"),
    ("programme.docx", "Voyages", "lisbonne|programme|itin[ée]raire|voyage", "le programme de Lisbonne", "Lisbonne, cinq jours\nJour 1 : arrivée, Alfama à pied, dîner près du belvédère\nJour 2 : Belém, le monastère, puis la tour\nJour 3 : train pour Sintra\nJour 4 : plage à Cascais\nPenser à réserver l'ascenseur et les billets du château"),
    ("exo.pdf", "École et études", "math|fraction|exercice", "les exercices de maths", "Mathématiques, classe de cinquième\nFiche d'exercices : les fractions\nExercice 1. Calculer 3/4 + 5/8.\nExercice 2. Simplifier 42/56.\nExercice 3. Un cycliste parcourt les 2/5 d'un trajet de 60 km. Quelle distance reste-t-il ?\nÀ rendre pour jeudi"),
    ("bulletin.pdf", "École et études", "bulletin|trimestre|note|scolaire", "le bulletin de notes", "Collège des Quatre Vents\nBulletin du premier trimestre\nClasse : 5e B\nFrançais 13,5, Mathématiques 11, Anglais 15, Sciences 14\nAppréciation générale : trimestre sérieux, participation à encourager."),
    ("four.pdf", "Notices et garanties", "four|notice|emploi", "la notice du four", "Four encastrable Brasello\nMode d'emploi\nRéglage de l'horloge : appuyez trois secondes sur M.\nFonctions : chaleur tournante, gril, sole.\nNettoyage par pyrolyse : retirez les grilles, durée 2 heures.\nNe pas ouvrir la porte pendant le cycle."),
    ("montage.pdf", "Notices et garanties", "[ée]tag[èe]re|montage|meuble", "le montage de l'étagère", "Étagère Lindal\nInstructions de montage\nContenu : 4 montants, 5 tablettes, 20 vis A, 8 équerres B\nÉtape 1 : assemblez les montants avec les vis A.\nÉtape 2 : posez les tablettes.\nFixez l'étagère au mur avec les équerres."),
    ("reunion.txt", "Travail", "r[ée]union|compte|[ée]quipe|planning", "les notes de la réunion d'équipe", "Réunion d'équipe du 9 novembre\nPrésents : Salma, Yann, Camille\n- Clôture mensuelle avancée au 28\n- Yann forme la nouvelle arrivante sur la paie\n- Prochain point client le 16 à 14 h\nÀ faire pour lundi : tableau des relances"),
    ("scan0044.pdf", "Travail", "cdi|contrat|travail|embauche", "mon contrat de travail", "CONTRAT DE TRAVAIL À DURÉE INDÉTERMINÉE\nEntre la société Ateliers Morvan et Mme Camille Aubert\nFonction : assistante comptable\nDate d'embauche : 5 septembre 2022\nPériode d'essai : deux mois\nRémunération brute mensuelle : 2 410 €\nHoraire hebdomadaire : 35 heures"),
    ("DSC_100.jpg", "Photos", "perroquet|ara|oiseau", "la photo du perroquet", "Animals/Parrot.heic"),
    ("DSC_101.jpg", "Photos", "manchot|pingouin|oiseau", "la photo du manchot", "Animals/Penguin.heic"),
    ("DSC_102.jpg", "Photos", "tournesol|fleur", "la photo du tournesol", "Flowers/Sunflower.heic"),
    ("Capture d’écran 2026-12-01 à 18.40.07.png", "Captures d’écran", "", "", "Musique\nÀ écouter\nPlaylists\nRécemment ajoutés"),
]


def picture(text, scan):
    """A paper seen by a phone or a scanner."""
    lines = text.split("\n")
    page = Image.new("RGB", (1240, 1754 if scan else 1500), "#fbfaf6")
    draw, y = ImageDraw.Draw(page), 120
    for index, line in enumerate(lines):
        font = ImageFont.truetype(ARIAL, 42 if index == 0 else 30)
        words, row = line.split(" "), ""
        for word in words + [None]:
            if word is None or draw.textlength(row + word, font=font) > 1000:
                draw.text((110, y), row, font=font, fill="#1b1b1b")
                y, row = y + 56, ""
            if word is not None:
                row += word + " "
    return page.rotate(0.6 if scan else -2, fillcolor="#e9e6df", resample=Image.BICUBIC).filter(ImageFilter.GaussianBlur(0.6))


def make(folder, files):
    folder.mkdir(parents=True, exist_ok=True)
    for number, (name, kind, _, _, text) in enumerate(files):
        path = folder / name
        if text.endswith(".heic"):
            subprocess.run(["sips", "-s", "format", "jpeg", f"{PHOTOS}/{text}", "--out", str(path)], check=True, capture_output=True)
        elif path.suffix in (".jpg", ".png"):
            picture(text, False).save(path)
        elif path.suffix == ".pdf" and number % 4 == 0:
            picture(text, True).save(path, resolution=150)  # a scan: no text inside
        elif path.suffix == ".pdf":
            from reportlab.lib.pagesizes import A4
            from reportlab.pdfbase import pdfmetrics
            from reportlab.pdfbase.ttfonts import TTFont
            from reportlab.pdfgen import canvas
            pdfmetrics.registerFont(TTFont("A", ARIAL))
            sheet = canvas.Canvas(str(path), pagesize=A4)
            for index, line in enumerate(text.split("\n")):
                sheet.setFont("A", 16 if index == 0 else 11)
                sheet.drawString(60, 780 - index * 24, line)
            sheet.save()
        elif path.suffix in (".docx", ".rtf"):
            with tempfile.NamedTemporaryFile("w", suffix=".txt", encoding="utf-8") as plain:
                plain.write(text); plain.flush()
                subprocess.run(["textutil", "-convert", path.suffix[1:], "-inputencoding", "UTF-8", plain.name, "-output", str(path)], check=True)
        else:
            path.write_text(text, encoding="utf-8")


if __name__ == "__main__":
    out = Path(sys.argv[1]).resolve()
    for split, files in (("a", A), ("b", B)):
        make(out / split, files)
    truth = {split: [{"name": n, "folder": f, "words": w, "ask": q} for n, f, w, q, _ in files] for split, files in (("a", A), ("b", B))}
    (out / "attendu.json").write_text(json.dumps(truth, ensure_ascii=False, indent=1), encoding="utf-8")
    print(out)
