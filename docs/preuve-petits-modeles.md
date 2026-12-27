# Ce que prouvent trois petits modèles

Mesuré le 25 décembre 2026 dans les vraies apps du Mac, avec des pages et des documents d’essai et quelques vrais sites.

**118 demandes réussies sur 206 jamais vues (57 %).** Écrites par un agent qui n’avait pas vu le code, jouées une seule fois, jugées sur ce qui était à l’écran. Cinquième journée, la plus récente : 28 sur 42 (67 %), 2,8 s de médiane, 9,3 s au plus long.

**Sur de vrais sites, le 27 décembre :** 139 cases justes sur 184 (76 %) dans onze tableaux jamais essayés, remplis depuis Wikipédia. Détail dans [vrais-sites.md](vrais-sites.md).

| Examen | Jamais vu | Rejoué après réglage |
|---|---|---|
| 1 | 22 / 40 | 38 / 40 |
| 2 | 24 / 44 | 35 / 44 |
| 3 | 25 / 40 | 39 / 40 |
| 4 | 19 / 40 | 33 / 40 (en plusieurs fois), 31 / 40 d’une traite après la reprise de Skyfall |
| 5 | 28 / 42 | 41 / 42 (en plusieurs fois) |

La première colonne est la bonne. Le réglage répare ses propres phrases et généralise peu.

| Tâche, au premier passage | Réussite |
|---|---|
| Lire une page | 33 / 40 |
| Retrouver un document et y répondre | 14 / 17 |
| Remplir un formulaire | 12 / 21 |
| Naviguer dans une encyclopédie | 12 / 20 |
| Boutique | 7 / 15 |
| Mail | 6 / 11 |
| Additionner et comparer factures et devis | 17 / 34 |
| Petits services du Mac | 10 / 20 |
| Corriger et réécrire une lettre | 3 / 13 |
| Comparer des onglets | 4 / 15 |

| Une étape prise seule, sur des exemples neufs | Réussite |
|---|---|
| Lire une facture | 13 / 13 |
| Demander avant un geste risqué | 60 / 60 |
| Comprendre le genre de geste | 75 / 82 |
| Choisir l’outil | 82 / 90 |
| Comprendre la règle d’un jeu | 10 / 11 |
| Retenir une routine et sa date | 37 / 42 |
| Répondre d’après une page | 35 / 40 |
| Compléter un tableau avec Wikipédia | 139 / 184 |
| Trouver un menu dans une app inconnue | 71 / 115 |

## Qui fait quoi

- **d1-2B** choisit : l’outil (82 / 90 sur des phrases neuves, 82 ms), le bouton, le document, oui ou non.
- **LFM3-1.7B** écrit : de quoi il est question, la réponse, un mot à changer, dans une forme fixe (schéma JSON).
- **LFM3-VL-2B** regarde les images.
- **Le code** calcule : dates, montants, comparaisons. Il vérifie que chaque mot cité est dans la source.

### Ce que la cinquième journée a raté

Quatorze demandes, dont treize passent depuis au rejeu. Ce qui a été changé vaut pour d’autres phrases, mais seul un nouvel examen dira combien :

- une question d’argent sur deux articles pressait un lien : le code additionne les prix de la page (`Counting.basket`) ;
- « remplis que le fournisseur et la période » : seuls les champs ou le bloc nommés sont remplis (`PaperForm.part`) ;
- « et le garage ? » après la chaudière relisait la facture de la chaudière (`ToolPick.isStillAbout`) ;
- la facture du plombier comptait dans « l’eau » (`Pile.isFor`) ;
- « du coût » entendu pour « du coup » partait sur Google (`Heard`) ;
- au rejeu, le modèle d’images a inventé une heure de sortie du four, « 180 minutes » pour 180 °C : une heure se calcule dans le code, jamais sur une image (`Recipe.ready`, `Eyes.wouldReckon`).

Reste ratée : « mon livret, il m’a rapporté combien l’an dernier ».

Ne jamais laisser le petit modèle affirmer une absence ni comparer des nombres : sur trois devis, « aucun acompte » alors que l’un demande 30 %, et deux semaines plus courtes que douze jours. Voir `OneByOne.swift`.

## Erreur grave corrigée

Une question pouvait cliquer : « elle bosse où cette dame ? » a pressé « Répondre » ; « j’ai emménagé quand ? » a proposé « Envoyer mon dossier » (il attendait un oui, rien n’est parti). Une question ne suit plus qu’un lien, une ligne ou « Semaine suivante » (`ToolPick.mayPress`).

## Rejouer

    DAY=reglage5 python3 scripts/journee.py /chemin/vers/un/dossier

Un nouvel examen s’appelle `bench/french/journee-final.json`, se joue une fois, puis devient un `journee-reglageN.json`.

## Face au Gemma de Skyfall, modèle contre modèle

25 décembre 2026, même Mac (M5 de base), mêmes textes. Gemma 4 E2B adapté par Skyfall tourne avec son propre moteur
(Neural Engine), les nôtres avec llama.cpp. Relu à la main : une réponse juste dite autrement compte juste.

| | Gemma de Skyfall (3,2 Go) | Survole |
|---|---|---|
| Choisir le bouton, 129 demandes en français | 97, en 0,08 s | d1 : 97, en 0,17 s |
| dont « rien ne convient » | 26/26 | 19/26 |
| Répondre d'après une page, 40 faits | 39 | LFM3 : 38 |
| Combiner deux informations, 8 questions | 3 | LFM3 : 6 |
| Dire que ce n'est pas dans la page, 24 questions | 21 | LFM3 : 23 |
| Nom du fournisseur, 29 factures | 29 | LFM3 : 28 |
| Temps par réponse (médiane) | 0,64 s | LFM3 : 0,46 s |

- Sur la qualité, l'échantillon ne permet pas de les départager ; les temps, si.
- LFM3 a un défaut que Gemma n'a pas : dès qu'on lui permet de répondre « je ne le vois pas », il le dit trop, jusque
  devant la bonne réponse (28 faits justes sur 40 au lieu de 38). Dans Survole, c'est d1 qui décide si la page répond.
- Gemma fait les trois métiers avec un seul fichier. d1 et LFM3 pèsent 3,5 Go à deux, 4,9 Go avec le modèle d'image.
- Il a été adapté sur les consignes de Skyfall, en anglais : le français des demandes n'est pas son terrain.
- Les 40 premières questions ont servi à régler l'app, pas cette consigne-ci, la même pour les deux.

## Savoir quel genre de geste est demandé

L'auteur de Skyfall annonce pour bientôt un Gemma juste à 98 % sur le genre de geste, contre 51 % pour l'actuel
(ses chiffres, ses tests, message du 24 décembre 2026). Même question ici, sur 82 demandes écrites pour ça, moitié en
français, moitié en anglais :

| | Bon genre | Se trompe en étant sûr (≥ 0,8) | Temps |
|---|---|---|---|
| d1-2B, sans l'adapter | 75 / 82 | 0 sur 34 | 83 ms |
| Gemma actuel de Skyfall | 66 / 82 | 11 sur 73 | 48 ms |

d1 est donc interrogé là-dessus avant qu'une supposition quitte l'écran (`ActKind.swift`) : si la demande vise l'écran,
pas de recherche ; si d1 pense à internet, la recherche part ; sinon Survole demande d'abord.

### Mesure à l'aveugle

Examen écrit par un agent qui n'a vu ni le code ni les examens d'avant : 16 écrans, 124 demandes en français parlé,
souvent sans le nom du bouton (« on sera deux »). Premier geste seulement, rien n'est exécuté. Joué une fois.

| | Juste | Propose le bon bouton | Geste faux | Geste faux, mais demandé d'abord | Réponse à côté | Ne sait pas | Temps médian |
|---|---|---|---|---|---|---|---|
| Survole avant | 66 | 5 | 18 | 1 | 14 | 20 | 0,58 s |
| Survole avec d1 en garde | 69 | 11 | 5 | 6 | 14 | 19 | 0,65 s |
| Skyfall du 25 décembre, son Gemma | 44 | 5 | 3 | 0 | 13 | 59 | 0,18 s |

- Le gain est dans les gestes faux (18 → 5), pas dans les gestes justes (53 % → 56 %).
- La note est stricte : sur les 5 gestes faux, deux ouvrent bien ce qui était demandé par un autre chemin (le fichier
  nommé, la recherche dans Musique).
- Skyfall n'est pas réglé pour le français : il refuse ou redemande, il se trompe peu.
- Les réglages faits ensuite d'après cet examen ne sont pas comptés ici.
- Rejouer : `python3 bench/french/gestes.py bench/french/gestes-reglage2.json` (cet examen, lu depuis : il ne prouve plus rien de neuf).

### Le reste n'a pas bougé

Bancs rejoués avant et après avoir repris tout Skyfall du 25 décembre 2026 : pilote web 47 demandes sur 51 (51 sur 52
pour Skyfall en anglais, sur ses propres tâches), factures et devis identiques, tri et recherche de documents
identiques, aucun geste risqué sans accord. Seules, l'une après l'autre : réponse sur une page 1,02 s dans les deux
cas, choix d'un geste 0,77 puis 0,75 s, un regard du pilote 155 puis 173 ms.
