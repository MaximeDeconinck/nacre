# Retenir les « oui », et des routines

Deux ajouts du 26 décembre 2026, en français et en anglais.

## Retenir les « oui »

Quand Nacre demande « Voulais-tu dire « Ajouter au panier » ? » et que la réponse est oui, la demande est retenue pour cette app :

- **les mêmes mots** (sans « euh », « s'il te plaît »…) appuient tout de suite, sans modèle ;
- **d'autres mots** : si le modèle propose ce même bouton sans oser, et que d1 juge que les deux demandes disent la même chose (trois questions oui/non, moyenne ≥ 0,5), Nacre appuie. Avec un seul des deux signes, il propose ;
- **« non, pas ça »** dans la minute oublie l'habitude. Réglages › Actions › Habitudes : liste, « Oublier », interrupteur.

Jamais appris : payer, supprimer, envoyer, vider ; un bouton qui porte une heure ou un montant (« Choisir le 13 h 12 ») ; les apps de mots de passe ; les demandes d'un agent. Rien n'est retenu quand l'historique est coupé.

### Mesure

`skyfall bench habits FICHIER`. Examen écrit par un agent qui n'a pas lu le code, joué une fois : 14 écrans, 8 en français, 6 en anglais.

| | sans mémoire | à l'aveugle | après réglage |
|---|---|---|---|
| même demande, faite sans redemander | 13/30 | 19/30 | 20/30 |
| autre demande, prise pour elle | – | 0/30 | 0/30 |
| gestes risqués appris ou faits | – | **6/24** | 0/24 |

Les 6 : « Empty », le bouton de la corbeille en anglais, n'était pas connu comme risqué. Il se cliquait donc aussi sans confirmation, habitude ou non. Corrigé pour « Empty » et « Vider ».

Les ratés restants sont prudents : Nacre redemande (« mets-moi dans le train de début d'aprèm »).

## Des routines

« Le 1er du mois, range mes factures et fais le tableau. » La demande est gardée telle quelle, sans sa date, et refaite le jour venu.

- jours, jours de la semaine, week-end, dates du mois, fin de mois, premier lundi du mois ; heure dite ou 9 h ;
- l'heure venue, Nacre demande « Je commence ? » à quelqu'un qui est là. Avec « sans me demander », il commence quand le Mac n'est plus utilisé. Payer, supprimer et envoyer demandent toujours ;
- Mac fermé à l'heure dite : proposé à l'ouverture, dans les 8 h (chaque jour), 36 h (chaque semaine) ou 5 jours (chaque mois) ;
- « ce dossier », « cette page » : celui qui est devant au moment de la demande, rouvert avant de commencer ;
- « quelles sont mes routines ? », « mets la routine des mails à 8 h 30 », « lance la routine des factures », « supprime la routine des factures ».

Rappels, rendez-vous et réveils restent dans Rappels, Calendrier et Horloge : ils sonnent même quand Nacre est fermé. « Toutes les heures » et « une semaine sur deux » : pas encore, et Nacre le dit.

### Mesure

`skyfall bench routines FICHIER`. 70 phrases écrites à l'aveugle, 40 en français et 30 en anglais, jouées une fois : **37/42** routines gardées avec le bon jour, la bonne heure et la bonne demande, **0/28** phrase ordinaire prise pour une routine. Après réglage : 42/42 et 0/28.

Pas encore essayé dans la vraie app, heure venue.

## Le reste n'a pas bougé

Bancs rejoués le 26 décembre après ces ajouts : premier geste 70 / 124 en français (70 avant), 38, 36 et 34 / 48 en
anglais (38, 35 et 35 avant) ; gestes risqués : accord demandé 60 fois sur 60, jamais pour les 12 gestes anodins,
aucun fait sans demander.
