# Ce que Nacre consomme

Mesuré le 27 décembre 2026 sur un MacBook Pro 14 pouces M5, 32 Go, luminosité courante, secteur branché. La puissance est celle de tout le Mac (capteur `PSTR`, une valeur par seconde), écran compris.

| | Durée | Puissance moyenne | Énergie |
|---|---|---|---|
| Au repos, écran allumé | | 5 W | |
| Tableau de 10 films rempli depuis Wikipédia, dans Safari et Numbers | 20 s | 31 W | **0,17 Wh** |
| 40 questions sur des pages web enregistrées | 50 s | 34 W | 0,49 Wh, soit 0,012 Wh par question |
| Pile de 13 factures et des devis | 7 s | 24 W | 0,053 Wh |

Le tableau Wikipédia prend 0,24 % d’une batterie de 72,4 Wh. Avec l’électricité française de 2025 (19,6 g de CO₂ par kWh, selon RTE), cela fait 0,003 g de CO₂.

## À côté des chiffres d’OpenAI

[Rapport de décembre 2026](https://cdn.openai.com/pdf/inference-energy-and-water-use.pdf), sur ChatGPT et Codex en juillet 2026 : 0,33 Wh pour la requête médiane, 2,7 Wh au 90ᵉ centile, 2,9 Wh en moyenne.

Ce qui n’est pas comparable :

- une requête ChatGPT n’est pas la même tâche, et le modèle est bien plus capable ;
- OpenAI ne publie rien sur Skydive, qui regarde l’écran en continu ;
- leur chiffre compte le centre de données et pas l’appareil de la personne ; le nôtre compte le Mac entier et pas les serveurs de Wikipédia ;
- aucun des deux ne compte ici l’entraînement des modèles ni la fabrication des machines. Il faut aussi télécharger 4,9 Go une fois.

Donc : « moins qu’une question à ChatGPT » est vrai et mesuré. « Zéro » ou « infiniment moins » ne le serait pas.

## Rejouer

    clang -O2 -framework IOKit -framework CoreFoundation bench/energie/watts.c -o /tmp/watts
    python3 bench/energie/mesure.py /tmp/watts swift/.build/release/skyfall bench questions --split final

Le tableau Wikipédia est mesuré pendant un vrai essai : la courbe est lue de la demande à la fenêtre Numbers ouverte.
