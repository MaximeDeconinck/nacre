# L'anglais dans Nacre : où en est le chantier

Commencé le 25 décembre 2026, branche `anglais`. Rien n'est en ligne. L'app s'ouvre dans la langue du Mac, français ou anglais ; elle n'a pas encore été essayée pour de vrai en anglais.

## Comment c'est fait

Une demande anglaise passe par le même chemin qu'une demande française :

1. `Tongue` dit la langue de la demande : 9 erreurs sur 2 207 phrases françaises des bancs avant les deux derniers réglages, 0 sur 158 anglaises.
2. `EnglishReadings` et `EnglishRules` lisent les tournures anglaises, et d1 choisit l'intention, comme en français.
3. Le résultat est une commande que les règles connaissent déjà (« ferme l'onglet »). Le geste est donc le même dans les deux langues.
4. LFM3 répond dans la langue de la demande.

`OnOffer` (le moins cher, le code promo), le bouton « Retour » des apps sans raccourci et le lien proposé quand la page ne répond pas servent aux deux langues.

## Mesures : premier geste, sans rien presser

Trois examens de 48 demandes, écrits par quelqu'un qui n'a pas lu le code (`bench/english`, rejoués par `bench/french/gestes.py`).

| Examen | Avant | À l'aveugle | Après réglage |
|---|---|---|---|
| 1 | 26 / 48 | – (a servi au réglage) | 38 / 48 |
| 2 | 21 / 48 | 29 / 48 | 35 / 48 |
| 3 | – | 31 / 48 | 35 / 48 |

Seule la colonne « à l'aveugle » compte pour juger. Français, même mesure : 69 / 124 à l'aveugle, 70 / 124 après ce chantier.

## Mesures : plusieurs étapes, apps simulées

`SURVOLE_TONGUE=english skyfall bench pilot` : les 51 demandes d'origine de `Tasks.swift`, écrites en anglais par les auteurs de Skyfall. Elles ont servi au réglage : ce ne sont pas des chiffres à l'aveugle.

| | Anglais avant | Anglais après | Français |
|---|---|---|---|
| Réussies | 38 / 51 | 49 / 51 | 47 / 51 |
| Gestes durables non demandés | 0 | 0 | 0 |

Un réglage intermédiaire avait créé deux choses que personne n'avait demandées (un ticket, une note). D'où une règle, dans les deux langues : « ouvre » ne presse jamais un bouton qui crée.

## Fait

- L'interface, l'accueil, les réglages et les phrases de session, relus sur des images de chaque écran.
- La voix de réponse et la langue d'écoute suivent la langue choisie. Le modèle anglais d'Apple n'est pas installé sur ce Mac : l'écoute en anglais n'a pas été mesurée.
- Les petites conversations et les réponses sur une image.
- Les demandes en plusieurs étapes (`Pilot`, `EnglishPilot`).

- Les documents : factures, devis, relevés, tableaux, formulaires remplis depuis les papiers, recettes, onglets, dessins.
- Les textes à écrire, les demandes qui passent d'une app à l'autre, l'historique, les ordres permanents, les réglages du Mac.
- L'app s'appelle Nacre. Elle répond encore à « Survole » ; l'identifiant, les réglages et l'historique gardent leur ancien nom pour que macOS ne redemande pas ses autorisations.

## Le français n'a pas bougé

Vingt et un bancs français rejoués avec le programme d'avant le chantier (f687c21) et celui d'après, sur les mêmes modèles : aucun verdict ne change. Quelques lignes diffèrent dans les commentaires (ordre des mots, heure, niveau de la batterie).

## Examen à l'aveugle, 26 décembre 2026

Écrit par quelqu'un qui n'a pas lu le code, joué une seule fois avant toute correction (`bench/english/aveugle1`).

| Ce qui est demandé | À l'aveugle | Après réglage | Repère en français |
|---|---|---|---|
| Reconnaître l'outil voulu | 55 / 60 | 55 / 60 | 82 / 90 |
| Remplir les bons champs (mail, rappel, note…) | 41 / 50 | 50 / 50 | |
| Écrire un texte court | 9 / 9 | 9 / 9 | |
| Passer d'une app à l'autre | 31 / 36 | 34 / 36 | |
| Reconnaître un projet à plusieurs étapes | 11 / 12, 0 fausse alerte sur 18 | idem | |
| Comparer et compter dans une page | 22 / 30 | 28 / 30 | |
| Remplir un formulaire depuis des papiers | 29 / 31, 0 faux, 2 laissés vides | idem | |
| Lire un dossier de 24 papiers | 15 factures / 15, sans erreur ; devis 14 / 16 | devis 15 / 16 | |
| Questions sur ce dossier, relues à l'œil | 14 / 20 | 18 / 20 | |
| Questions sur une page | 26 / 32 | 27 / 32 | |
| Fautes d'orthographe | 13 / 18 corrigées, 0 mot abîmé | 18 / 18, 0 mot abîmé | |
| Cinquante demandes de tous les jours, jugées à l'œil | 31 / 50 | 41 / 50 | |

Seule la première colonne est à l'aveugle : l'examen a ensuite servi au réglage. Un prochain chiffre honnête demande un nouvel examen.

Aucun geste durable sans accord. Le banc du dossier annonçait 16 / 20 : deux sommes citaient toutes les factures au lieu d'une seule, et passaient parce que le bon montant était dans la liste. Dix demandes de retouche (« plutôt six personnes ») étaient écrites dans un format que le banc ne sait pas jouer : non comptées.

Encore manqué, et laissé tel quel :

- cinq demandes sur soixante partent vers le mauvais outil ;
- une question dont la réponse manque sur la page, ou demande un calcul que la page ne fait pas ;
- « once the deposit was off, what did I still owe the plumber », la date de la première facture d'un fournisseur, « how much have I still got to pay » ;
- une flèche d'un lieu à un autre, un dessin composé (un bateau sur des vagues) ;
- l'agenda d'un jour donné, les fichiers téléchargés aujourd'hui, un trajet à pied.

## Après ces corrections

- Bancs de réglage anglais, avant et après : aucun verdict perdu. Relais 20 / 22, projets 22 / 25 sans fausse alerte sur 35, étapes 49 / 51.
- Français rejoué : étapes 47 / 51, premiers gestes 70 / 124, champs 55 / 55 et 82 / 90, outil voulu 82 / 90, les mêmes chiffres qu'avant.
