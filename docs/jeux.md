# Jouer à un jeu d'après sa page

27 décembre 2026, en français et en anglais.

« Fais ce test. » La phrase ne dit rien des règles, la page si. **d1 2B** les lit une fois et choisit une façon de jouer parmi huit ; le code regarde l'écran, retient et clique. Aucun nom de site n'est écrit dans le code.

## Qui fait quoi

| | qui | combien de temps |
|---|---|---|
| comprendre la règle | d1 2B, une seule fois | 0,27 s |
| voir un changement, retenir, cliquer | le code (`GamePlayer.swift`) | 30 à 40 ms |

Un petit modèle répond en 100 ms au mieux : trop lent pour des réflexes. Il choisit, il ne joue pas. Un score de réflexe ou de mémoire mesure donc le code, pas le modèle.

## Les huit façons de jouer

Attendre une couleur ; cliquer des cibles ; retenir un nombre ; dire « vu » ou « nouveau » ; suivre des numéros dans l'ordre ; refaire une suite ; retrouver des cases ; recopier un texte.

Sous 0,5 de certitude, ou si la page est autre chose (article, boutique, formulaire, jeu à d'autres règles), Nacre ne joue pas.

## Mesures

### Comprendre la règle, sans écran

`skyfall bench games FICHIER` : d1 lit une page inventée et choisit.

| pages | jeux reconnus | pris pour un autre jeu | autres pages laissées |
|---|---|---|---|
| réglage, 20 pages | 13 sur 13 | 0 | 7 sur 7 |
| **examen, 16 pages, joué une fois** | **10 sur 11** | 1 | 5 sur 5 |

### Pour de vrai, sur Human Benchmark, dans Safari

« Fais ce test », une fois par page. Avant cette nuit : 0 sur 2 essais.

| test | résultat | durée |
|---|---|---|
| temps de réaction | 27 ms (médiane des humains d'après le site : 273 ms) | 26 s |
| visée | 37 ms par cible | 3 s |
| frappe | 2 329 mots par minute | 4 s |
| mémoire des nombres | 19 chiffres | arrêt à 3 min |
| mémoire visuelle | niveau 31, trois vies intactes | arrêt à 3 min |
| suite de cases | niveau 21, sans erreur | arrêt à 3 min |
| test du chimpanzé | 41 | 32 s |
| mémoire des mots | 6 333 mots, 0 erreur | arrêt à 3 min |

Plusieurs de ces tests ne finissent jamais pour qui n'oublie rien : Nacre s'arrête à trois minutes et dit jusqu'où il est allé.

## Ce que les ratés ont appris

- **Mémoire visuelle** : bloquée au niveau 1, puis 2, puis 4. Trois causes trouvées une à une avec une trace (`GAME_TRACE=1`) : une publicité blanche prise pour une case ; des clics perdus pendant que les cases se retournent ; des cases vues de tranche au milieu de l'éclair, crues éteintes. Maintenant, les cases doivent rester éteintes 0,25 s, et celles qui n'ont pas pris le clic sont recliquées.
- **Frappe** : le cadre blanc du texte coupait le plateau en deux.
- **Règles** : d1 seul confondait deux jeux de cases ; un choix unique et une question par jeu, puis la moyenne des deux, les séparent.

## Limites

- Trois minutes au plus.
- Un jeu à d'autres règles n'est pas joué.
- Les scores ne sont pas enregistrés sur le site : aucun compte n'est ouvert.
