# L'interface de Nacre

Refaite le 26 décembre 2026, d'après une image de la prochaine interface de Skyfall et les règles « apple-design »
d'Emil Kowalski (lues, pas installées).

## Règles

- **Une surface neutre, celle du système.** Un seul bleu, pour ce qu'on peut presser. Le rouge pour les erreurs.
- **La nacre ne montre que ce qui vit** (`Pearl.swift`) : trois fils qui suivent la voix, un reflet qui court sur le bord
  de l'encoche pendant le travail. Rien d'autre n'est irisé, sauf la barre d'avancement.
- **Dire une chose une fois.** Si la carte pose une question, la barre dit « À toi de répondre ». Si la carte propose
  d'annuler, la barre ne le propose pas.
- **La demande s'efface** (en gris) dès qu'il y a une réponse.
- **« Stop » reste** tant que la carte n'a pas de « Non » ni d'« Annuler » (autorisation d'une app, question ouverte).
- **Mouvement** : ressorts sans rebond, qu'on peut retourner en route ; le bouton réagit dès l'appui ; le texte arrive
  flou puis net. « Réduire les animations », « Réduire la transparence » et « Augmenter le contraste » sont suivis.
- **Confirmer** : l'appui se voit tout de suite, l'action part au relâcher dans le bouton, glisser dehors y renonce.
  Seul un vrai clic compte, comme avant.

## Pas repris de Skyfall

Le pied de carte toujours affiché (durée, « Local model ») et l'interface seulement sombre.

## Dormir en silence

Le micro peut rester ouvert toute la journée. Avant, chaque niveau sonore, même nul, redessinait tout 30 fois par
seconde. Maintenant le silence n'est dit qu'une fois par seconde (`MicLevel.isNews`), et le logo comme le fil ne
bougent que si une voix est entendue ou si Nacre travaille (`Wakeful`).

## Vérifier

- `swift build`, puis `.build/debug/SkyfallApp --snapshots DOSSIER --snapshot-language fr` : chaque écran en image.
- Le même avec `--film` : l'encoche qui s'ouvre et se ferme, 30 images par seconde.
- `ThemeTests` : 4,5:1 au moins pour chaque texte, sur page noire et sur page blanche. À 0,90 d'opacité, le bleu
  tombait à 4,36:1 ; d'où 0,92.

## Sur la page

Depuis le 27 décembre 2026, la page montre la même apparence que l'app : la bande est dessinée avec la formule de `Pearl.swift` (`.fil` dans `site/index.html`), et les films tournés avec l’ancienne apparence ont été refaits.

Un dessin sur l'écran (« Entoure le total ») s'efface dès que la page, la fenêtre ou l'app change : `DrawnOver.swift`.
