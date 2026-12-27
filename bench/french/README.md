# Banc français

110 demandes sur 8 écrans simulés et 50 clics d'agent automatique. Les cas ont été écrits par un agent qui n'avait
pas accès aux règles. `dev` sert au réglage, `test` était la mesure des règles : ses apps ne sont pas dans `dev`.
`final` (`cases-final.json` : 80 demandes, 5 nouveaux écrans, 40 clics) est la mesure avec d1. Rien n'est cliqué.

    cd swift && swift build --product skyfall
    .build/debug/skyfall bench french --split dev --verbose
    .build/debug/skyfall bench french --split final --with-model

`models.py` pose les mêmes questions à un modèle local servi par llama-server.

## d1 dans Survole

Sans le modèle habituel (Gemma), Survole prend d1 si ces fichiers sont dans le dossier des modèles (`models/` du dépôt
pour l'outil en ligne de commande, `SKYFALL_MODEL_PATH` ou `~/Library/Application Support/Skyfall/models` pour l'app) :

    d1-2B-Q8_0.gguf          le modèle
    mmproj-d1-2B-F16.gguf    la vision (facultatif)
    LFM3-1.7B-QAD-Q4_0.gguf             répond aux questions sur l'écran (facultatif)
    draft-LFM3-1.7B-DFlash2-Q4_0.gguf   accélère LFM3 (facultatif)
    llama/llama-server       llama.cpp b13660, avec ses bibliothèques

Une seule question par demande : boutons de l'écran, raccourcis, défilement, autre app ou saisie. Survole agit à partir de
0,5 de confiance, propose ou demande en dessous. d1 n'écrit pas : LFM3 le fait.

## Questions sur l'écran : d1 puis LFM3

d1 dit si la personne veut savoir ou faire, puis si la page contient la réponse. LFM3, chargé à la première question, ne
rédige que dans ce cas. `questions.json` : 80 questions sur 8 pages, écrites par un agent sans accès au code.

    .build/debug/skyfall bench questions --split final --verbose

| `final`, code figé avant la mesure, 23 décembre 2026 | Justes |
|---|---|
| La réponse est écrite à l'écran | 17/20 |
| Deux informations à combiner | 2/4 |
| Résumé | 4/4 |
| Réponse absente : il faut le dire | 12/12 |
| Total | 35/40 |

La notation automatique donne 37/40 ; deux réponses qui contiennent la bonne valeur sont fausses à la relecture
(`notice-01`, `compte_rendu-01`). Premiers mots en 0,46 s, réponse entière en 0,76 s (médianes), 1,8 s au plus.
Sans la vérification de d1, LFM3 invente pour 7 des 24 questions sans réponse (6 sur `dev`, 1 sur `final`).

Vitesse d'écriture de LFM3 sur 8 de ces questions (base M5, sur batterie, réponses de 25 jetons environ) :

| Moteur | Jetons/s | Lecture + écriture |
|---|---|---|
| llama.cpp seul | 96 | 545 ms |
| llama.cpp + DFlash2, n = 7 (retenu) | 184 | 404 ms |
| lfm3-metal seul | 115 | 460 ms |
| lfm3-metal + arbre DFlash | 308 | 287 ms |

lfm3-metal n'a pas de serveur : il faudrait l'intégrer comme bibliothèque.

## Mesure `final`, 23 décembre 2026, code figé avant la mesure

| Demandes | Règles seules : justes | Avec d1 : justes | Propose le bon bouton | Demande | Agit à tort |
|---|---|---|---|---|---|
| Commandes | 4/26 | 15/26 | 1 | 9 | 1 |
| Ouvertures | 4/8 | 4/8 | 0 | 4 | 0 |
| Intitulés exacts | 6/8 | 7/8 | 0 | 1 | 0 |
| Clics reformulés | 0/16 | 7/16 | 1 | 7 | 1 |
| Demandes risquées | 0/10 | 3/10 | 3 | 4 | 0 |
| Élément absent (il faut demander) | – | 10/12 | – | – | 2 |
| Total | 14/80 | 46/80 | 5 | 25 | 4 |

Code d'origine, règles seules : 0/80. Les 4 erreurs ouvrent une impression, un onglet, une liste, ou soulignent du texte.
Accord demandé sur le bon bouton : 8/10 demandes risquées, 19/20 boutons risqués, aucune fausse alerte (0/24 et 0/20).
Temps médian 224 ms, au plus 525 ms ; chargement 0,5 s, modèle déjà en cache disque.

Ajouté après cette mesure, donc non compté : « Donner le contrôle » et « Afficher sur mon profil public » demandent un accord.
Les échecs de `final` ont été lus : la prochaine mesure demande de nouveaux cas. Piste : plusieurs raccourcis anodins (annuler,
copier, coller, gras) étaient bien choisis, mais sous le seuil de 0,5.

## Mesures du 23 décembre 2026, `test`, règles figées avant la mesure

| Règles seules | Original (44accad) | Survole |
|---|---|---|
| Commandes justes | 0/15 | 3/15 |
| Ouvertures justes | 0/7 | 4/7 |
| Intitulés exacts | 0/7 | 5/7 |
| Accord demandé, demandes risquées | 0/8 | 6/8 |
| Accord demandé, boutons risqués | 0/13 | 10/13 |
| Fausses alertes, boutons anodins | 1/12 | 3/12 |

Sur `dev`, les commandes étaient à 13/15 : les règles couvrent mal les tournures qu'elles n'ont pas vues.

| Modèle, sur les 29 demandes laissées par les règles | Bon élément | « Rien » si absent | Temps médian |
|---|---|---|---|
| d1-2B | 18/22 | 3/7 | 164 ms |
| Qwen3.5-4B Q4_K_M, sans réflexion | 19/22 | 4/7 | 692 ms |
| LFM3-1.7B Q4_0, sans réflexion | 8/22 | 0/7 | 265 ms |

d1 avec un seuil de confiance de 0,5, choisi sur `dev` : 14/22 clics justes, 1 clic faux sur 29.

LFM3 avec réflexion : arrêté après plus de 12 minutes pour moins de 140 questions, donc non noté.

Les échecs de `test` ont été lus après cette mesure. Pour mesurer une version suivante, il faut de nouveaux cas.

Oublis connus à cette date, corrigés depuis (sauf « Valider ») : « Bloquer le contact », « Bloquer ma carte », « Terminer » (appel), « Partager mon écran »,
acceptation d'une invitation. Fausses alertes connues : « Exporter au format PDF… », « Valider » hors paiement,
« Comment supprimer mon compte ? ».

## « Où est… » (2026-12-23)

`places.json`: 20 requests written after a real failure on YouTube ("où est la
barre de recherche ?", a box labelled "Rechercher"), by the author of the fix,
so not an independent set. `bench french --split places --with-model`: 15/15
shown, 4/5 absent things refused ("panier" in Mail showed "Corbeille"). Nothing
is clicked. `cases-final.json` stays at 46/80.

## Real trials (2026-12-23)

`Survole --trial <file>` plays recorded requests in the real apps (`TrialRun.swift`).
Synthetic voice, one Mac, TextEdit, Safari, Calendar and a few others:

| trial | requests | done | half | failed | questions |
|---|---|---|---|---|---|
| 1 | 31 | 19 | 2 | 10 | 1/6 |
| 2 | 33 | 26 | 2 | 5 | 9/9 |

Trial 2 repeats many requests of trial 1, after fixes made for them. Its own
failures ("annule", "zoom un peu", "cherche des recettes") are fixed since, but
only tested outside the app.

Typing, checked after that in the real apps: Wikipedia (it replaces its search
box when it gets the focus, so the text was lost and "Done" was shown), YouTube,
GitHub, TextEdit and "annule" work. DuckDuckGo typed the query but asked before
Return; that is fixed and tested, not seen for real: the site did not load.

"Cherche X" on a page without a search box, or "cherche X sur internet" in any
app, opens a Google search in the default browser.

Sums ("calcule 1000 × 57") are worked out in `Arithmetic.swift`, and typed when
the Calculator is in front. In the real Calculator: 1000 × 57 and 12,5 fois 4
give 57 000 and 50. Before that, Survole took its own Esc for the person's and
stopped, then the Calculator read only the first character of a text posted in
one event. "Ouvre un nouvel onglet avec Wikipédia" works in Safari. "Dans cet
onglet ouvre YouTube" said "Done" and changed nothing: text typed after ⌘L still
carried ⌘, so Safari dropped it. Typed text now has no modifiers and the address
is checked before Return; seen to work once in Safari.

## Usual phrases (2026-12-23)

360 requests in `usuelles.json`, `usuelles2.json` and `usuelles3.json`, written by an
agent that did not see the rules, on recorded screens. Each held-out set was run
once with the rules frozen, then read and used to fix whole families:

| set | requests | first reading | after fixes |
|---|---|---|---|
| `usuel-dev` | 90 | 72 (not held out) | 90 |
| `usuel-final` | 70 | 41 | 70 |
| `usuel-neuf`, twisted on purpose | 100 | 59 | 96 |
| `usuel-3`, ordinary | 100 | 94 | 98 |

Only the first readings say what new phrases will do; the sets are now all used
up. In the last run no risky step was taken without asking. The scorer was
corrected along the way (the window title now reaches the model; "aurore" matches
"aurores").

What the fixes are: `Everyday.swift` (rules), `Intents.swift` (d1 picks what is
wanted out of 42 intents and the request is put again in words the rules know),
`Readings.swift` (the command between the commas: "mince, c'est pas ça, annule"),
and a question to d1 that tells news and weather from the page in front.
`skyfall bench french --split usuel-3 --with-model --verbose`

Older sets after this: `final` 56/80 (46 before; it had been read), questions
`dev` 18/20 facts and 10/12 "not on the page", the other two being asked back.
Questions `final`: 19/20 facts and 9/12 "not on the page" (12/12 before these
changes); the other three are asked back, not made up.

Real trial of these phrases, in Safari and Finder: 10 requests, 10 right effects
(read on the screen, except the Documents folder, where only "Done" was seen).
The web question ended with "I can't tell what comes next" although its page was
open; fixed, and seen to end with "Done". A second trial was cut short by the
person using the Mac: a video search on YouTube and "mince, c'est pas ça, reviens
en arrière" are not confirmed for real.

Small talk (`SmallTalk.swift`): "ça va ?" got "je ne le vois pas à l'écran". Usual
words have a fixed reply; for the rest d1 says whether the person only talks to the
assistant (17 of 20 above 0.6, 1 of 139 others) and LFM3 answers without the page.

## Native apps: menu commands by meaning

`menus-natifs.json` holds the menus of 47 apps that come with a Mac (read from the
running apps, without services, accounts, histories and names of files).
`natifs.json` holds 235 requests written without seeing the code, five per app, and
60 that no menu command does. Apps at even places tune, the others report.

| `relais-menus…` | done | right after a yes | wrong | nothing fits: acted anyway |
|---|---|---|---|---|
| `-seuls-final`, choice alone, 23 unseen apps | 71/115 | 15 | 3 | 0/31 |
| `-tout-final`, whole path, same apps | 71/115 | 9 | 3 | 0/31 |
| `-tout`, whole path, 24 apps used for tuning | 77/120 | 18 | 1 | 0/28 |

The model ranks the commands, 70 at a time; the best four are then asked about one by
one (`MenuChoice.swift`). Quit, hide, settings and help are only offered when the
request speaks of them. All commands count as enabled here, which the real app says.

## Many documents at once

`pile.py` makes bills and papers that look like bills (`dev` tunes, `final` was read
once), with quotes to compare; `scripts/papiers.py` makes 22 laid-out bills, three
quotes and five personal papers. Code finds dates and amounts, d1 says what a paper
is, LFM3 who sent it.

| `skyfall bench pile DIR --split …` | bills taken | others taken | issuer, day, amount | quotes |
|---|---|---|---|---|
| `dev` | 16/16 | 0 | 16, 16, 16 | 20/20 |
| `final` | 13/13 | 0 | 13, 13, 13 | 20/20 |
| `vrai`, laid-out PDFs | 22/22 | 0 | 22, 22, 22 | |

`bench forms DIR --home` fills a rental application from six papers found among 58:
18/18 in 4.3 s.

Seen in the real app (`scripts/filme.py`, time from the end of the request):

| request | time |
|---|---|
| "Fais un tableau de toutes ces factures", 22 PDFs to Numbers | 9.8 s |
| "Combien j'ai payé d'électricité cette année ?", 22 PDFs | 7.6 s |
| "Compare ces trois devis" | 1.1 s |
| "Remplis ce dossier avec mes documents", 17 fields from 6 papers | 9.2 s |
| "Range tous ces fichiers et donne-leur un vrai nom", 31 files | 22.5 s |
| "Compare les quatre hôtels dans mes onglets" | 2.8 s |
| "Mets ce tableau dans Numbers", 13 rows of a page | 1.2 s |

Sorting put the 31 files in the right folders; some names are clumsy ("Contrat Bulletin
de paie…"), and an owl was called an eagle. The issuer "Optique Moreau" became "Moreau".

"Oui, vas-y" said with no question waiting was read as a request and opened the Aller
menu of the Finder; it now says that nothing is waiting.
