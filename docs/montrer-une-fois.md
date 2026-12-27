# Montrer une tâche une fois

27 décembre 2026, en français et en anglais.

« Regarde, je te montre comment déclarer mes soins. » La personne fait la tâche une fois, à la main. « C'est fini. » Nacre dit ce qu'il a retenu et propose de continuer avec les autres documents du dossier. Plus tard, « déclare mes soins » refait la même chose.

## Ce que Nacre retient

- les boutons et entrées de menu pressés, par leur nom ; le texte que contiennent les champs quand la personne les quitte ; **jamais les touches** ;
- rien dans un champ de mot de passe, une saisie protégée ou une app de mots de passe ;
- le document d'où vient la tâche : celui qui est ouvert dans Aperçu, ou choisi dans le Finder.

Dix minutes au plus, puis Nacre cesse de regarder. Sa carte se replie après deux secondes, pour ne pas couvrir ce qu'on montre.

## Du geste à la tâche

1. Une valeur tapée qui se trouve dans le document (« 12/03/2026 » pour « 12 mars 2026 », « 26,50 » pour « 26,50 € ») devient une case à remplir. Le reste est refait tel quel.
2. Pour chaque autre document, **LFM3 1.7B** relève les mêmes informations avec un seul exemple : le document montré et ce que la personne en a tiré. Seul ce qui se trouve mot pour mot dans le document est gardé, puis écrit dans la même forme que l'exemple.
3. Pour une liste (« Type de soin »), **d1 2B** choisit l'entrée, lue de deux façons : un choix unique, puis une question par entrée. S'il est sûr d'une autre entrée que la personne pour le document montré, la liste ne dit pas ce qu'est le document : la même entrée est reprise à chaque fois, et Nacre l'annonce (« Choisir toujours »).
4. Un total ou une date de facture est aussi compté par le code. Si le code et LFM3 ne sont pas d'accord, rien n'est écrit : c'est une question.
5. **Il ne manque qu'une valeur** : une fois les autres documents saisis, Nacre la demande. « soin-07.pdf » : « Praticien », c'est « Dr Inès Vidal » ? On répond « oui », ou la bonne valeur (« le 22 mai »), ou « non » pour laisser le document. Quand d1 hésite, il propose les deux. Une réponse qui n'est ni dans le document ni dans la liste n'est pas prise pour une réponse.
6. S'il manque plus d'une valeur, ou si c'est un autre genre de document, il est laissé et nommé dans le bilan.
7. Tout est lu avant de toucher à l'écran. Un bouton risqué (payer, envoyer, supprimer) redemande un oui à chaque fois.

## Une liste, et un site qui propose plusieurs réponses

« Regarde, je te montre comment faire mes courses » : la liste est ouverte dans TextEdit ou Notes, la personne cherche le premier produit et presse son bouton. `ShownEach.swift` :

1. **La liste** : une ligne par chose, sans le titre ni les puces. Elle est lue comme un tableau d'une colonne.
2. **Le bouton** : « Ajouter au panier 4 tranches de saumon fumé bio » ne sera pas pressé pour les blinis. Ce que les boutons de la page ont en commun (« Ajouter au panier … », « Ajouter … au panier ») est gardé ; le reste est la chose.
3. **Le choix** : le code garde les produits qui contiennent tous les mots de la ligne. S'il en reste plusieurs, **d1 répond pour chacun, à part** : est-ce simplement « saumon fumé », et pas un autre produit ni un plat qui en contient ? Le premier oui, dans l'ordre du site, est pris. Si aucun produit n'a tous les mots, il faut un oui franc ; sinon la ligne est laissée et nommée dans le bilan.
4. **L'attente** : les résultats de la recherche d'avant ne comptent pas ; la page doit avoir changé et ne plus bouger.
5. **Le panneau qui ne vient qu'une fois** (« Choisir plus tard ») : fermé s'il revient, oublié sinon.

6. **Le même onglet** : en navigation privée, un autre onglet est un autre panier. La première ligne ne rouvre donc pas la page.

La commande reste à la personne : payer ou commander n'est pas une étape refaite sans un oui.

`skyfall bench each bench/habitudes/courses.json` : des noms relevés sur les vrais sites de Picard et d'Ikea le 27 décembre 2026.

| lot | d1 | le premier de la page |
|---|---|---|
| réglage, 34 recherches | 32 | 28 |
| examen, 30 recherches jamais vues | **28** | 18 |

0,12 s par choix. Avant cela, un choix unique entre tous les produits donnait 29 sur 34 : les produits équivalents se partagent les points, et un intrus passe devant. Les deux ratés de l'examen : une purée de carotte, potiron et patate douce pour « purée de carottes », des oursons glacés pour « glace chocolat ».

## Mesures

### Banc, sans écran

`python3 bench/habitudes/soins.py DOSSIER [frais | voiture | maison | garanties]`, puis `skyfall bench shown DOSSIER --lessons N`. Chaque document sert à son tour d'exemple pour tous les autres. Tout est inventé.

Chaque lot a d'abord été joué une fois sans avoir servi au réglage ; ce passage-là est l'examen.

| lot | au premier passage : justes / fausses / laissées | après correction |
|---|---|---|
| soins, 12 documents (réglage) | – | 424 / 0 / 16 sur 440 |
| frais de voyage, 10 documents | 252 / **8** / 28 sur 288 | 260 / 0 / 28 |
| carnet auto, 8 documents | 186 / **12** / 12 sur 210 | 192 / 0 / 18 |
| factures de la maison, 9 documents | 261 / **2** / 17 sur 280 | 270 / 0 / 10 |
| achats sous garantie, 11 documents | 339 / **3** / 18 sur 360 | 339 / 0 / 21 |

Au premier passage du dernier lot, huit montants écrits 1149,00 au lieu de 1 149,00 comptent comme justes.

Ce que chaque examen a appris :

- **frais** : d1 doutait de l'entrée « Téléphone », et Nacre la reprenait alors partout. Un doute laisse maintenant d1 juger chaque document ;
- **carnet auto** : « Plaquettes et disques » pris pour « Pneus ». La seule erreur de d1 sur 27 documents avait 0,18 d'avance sur l'entrée suivante, les bonnes réponses 0,30 ou plus : le seuil est à 0,25. Faire voter LFM3 aussi a été essayé et écarté : 81 % de bonnes entrées contre 96 % pour d1 ;
- **maison** : « Facture n° 2026-EB-0931 » recopié en entier au lieu de la référence ;
- **garanties** : le prix de l'article (519 €) pris pour ce qui a été payé (549 €). D'où le total compté aussi par le code.

Aucun document sans rapport (ordonnance, plan, attestation, règlement, notice) n'a été saisi : 53 fois sur 53.

En tout après correction : 1 485 valeurs justes, 0 fausse, 93 laissées. Ces chiffres-là ne sont plus un examen : les lots ont servi à corriger.

Les questions, sur les cinq lots : 72, dont 56 où « oui » est la bonne réponse, 13 où la bonne est l'une des deux proposées, 3 où il faut la dire. Aucune sur un document qui n'a rien à voir.

Environ 0,2 à 0,3 s par document. Quand deux bancs tournent ensemble, la lecture d'images de macOS échoue parfois ; le document est alors laissé, jamais inventé.

### Pour de vrai, dans Aperçu et Safari

**Remboursements** : un reçu montré à la main, 11 documents restants, quatre cases dont une liste.

- 8 documents saisis en 31,5 s, 32 valeurs sur 32 justes, dont une photo ;
- deux questions, deux réponses (« le 22 mai », « oui ») : les 2 documents suivants, 3,7 s chacun ;
- l'ordonnance laissée et nommée : rien à déclarer. **10 documents à saisir, 10 saisis.**

**Plus tard** : un nouveau reçu ouvert dans Aperçu, « déclare ce soin » : 6 s, 4 valeurs sur 4. Le dossier entier redemandé : « Rien de nouveau à saisir. 9 étaient déjà faits. »

**Carnet d'entretien** : cinq cases, dans un formulaire qui s'ouvre sur une deuxième page. 5 factures en 23,7 s, 25 valeurs sur 25 ; l'attestation d'assurance laissée.

La main de l'essai est simulée par des événements de souris et de clavier ordinaires (`hand click`, `hand type`, `hand pick` dans TrialRun.swift).

## Jamais deux fois

Nacre garde l'empreinte de chaque document saisi (son contenu, pas son nom ni sa place). Redemander la tâche ne fait que les nouveaux. « Déclare mes soins quand même » les refait. Une tâche arrêtée en route ne marque pas le document en cours.

« Déclare ce soin » prend le document ouvert dans Aperçu, ou celui qui est choisi dans le Finder ; sinon, tout le dossier.

Un document montré que Nacre n'arrive pas à lire, ou qui ne contient rien de ce qui a été tapé, ne sert pas d'exemple : sans cela, les mêmes valeurs seraient recopiées partout.

## Quand le site refuse

Pendant la démonstration, Nacre regarde si le formulaire se vide (ou disparaît) une fois envoyé. Si oui, il attend la même chose après chaque document, jusqu'à 2,5 s. Des cases encore remplies veulent dire un refus : Nacre s'arrête, cite la phrase nouvelle de la page, laisse ce document et propose de continuer avec les autres. Le document refusé n'est ni marqué comme fait, ni retenté dans la foulée.

Essai réel, avec un formulaire qui refuse plus de 200 € : « Le site n'a pas pris « IMG_2207.jpg ». Il dit : « Au-delà de 200 €, joignez un devis à la demande. » Je te le laisse. Je continue avec les 7 autres documents ? » Puis « oui », et les 7 sont saisis.

Le message est ce qui apparaît sur la page après l'envoi, quels que soient ses mots (« Ce reçu figure dans votre dossier de novembre. »). Un refus au milieu du lot : les documents d'avant sont comptés, ceux d'après proposés.

## Joindre le document

Si la personne joint le document pendant la démonstration, Nacre joint à chaque fois le bon : le fichier du document en cours, pas celui qui a été montré.

- Il reconnaît la fenêtre de choix de macOS à son cadre et ne regarde pas les fichiers qu'elle liste. Une fois refermée, le nom affiché par la page dit ce qui a été joint.
- Pour refaire, il ouvre la fenêtre et donne le chemin entier (⇧⌘G).
- Un fichier ne part que vers le site où la personne l'a joint, jamais vers un autre.
- Si le fichier joint n'est pas le document ouvert (un RIB, par exemple), Nacre dit qu'il ne sait pas le refaire et ne continue pas.
- Un formulaire qui ne demande qu'un fichier marche aussi : rien à lire, chaque document est envoyé.

Avant cela, un fichier joint aurait été retenu comme « cliquer sur soin-01.pdf », et le même reçu serait parti pour tous.

## Depuis un tableau

Avec un tableau ouvert dans Numbers, on montre une ligne, Nacre saisit les autres.

- Ce qui a été tapé est retrouvé dans les cellules d'une ligne : chaque case du formulaire a alors sa colonne. Aucun modèle là-dedans, une cellule est recopiée telle quelle ou écrite comme la première (« 12 mars 2026 » → 12/03/2026, « 26,50 € » → 26,50, « Camille Aubert » → Camille et Aubert).
- Les titres et le total ne sont pas des lignes. Si les colonnes changent de place le mois suivant, leurs titres les retrouvent.
- Une cellule vide est demandée. Un mot que la liste du site n'a pas aussi : « « Covoiturage » n'est pas dans la liste « Motif ». Je choisis quoi ? » La réponse vaut pour toutes les lignes, et pour les fois d'après.
- Chaque ligne faite laisse une empreinte : la ligne n'est pas saisie deux fois.
- Numbers ne donne ses cellules qu'à une app d'assistance : Nacre se déclare ainsi le temps de lire (`AXEnhancedUserInterface`), sans script ni autorisation de plus. Rien n'est sélectionné ni copié.

Essai réel : 24 trajets, dont un montré. Les 23 autres saisis, 115 valeurs sur 115 : 21 lignes en 39 s, puis deux questions. Le mois d'après, 4 lignes aux colonnes mélangées en 9,5 s.

Limites : essayé dans Numbers seulement (Excel n'est pas installé ici, Google Sheets ne montre pas ses cellules). « Jean Pierre Martin » ne se coupe pas tout seul en prénom et nom.

## Sur une épreuve publique

[RPA Challenge](https://rpachallenge.com/) sert à comparer les robots de saisie : dix personnes dans un tableau Excel, sept cases par personne, et **les cases changent de place après chaque envoi**. Le site compte lui-même les cases justes.

Le 27 décembre 2026, avec le tableau de l'épreuve ouvert dans Numbers : une personne saisie à titre d'exemple, les neuf autres par Nacre. **70 cases sur 70, 100 %**, 18,9 s pour les neuf (le compteur du site, 44,9 s, comprend l'exemple et la question). Un seul oui, donné au premier « Submit ».

Quatre défauts trouvés en chemin, corrigés pour tous les sites :

- Les cases n'avaient pas de nom pour une app d'assistance : le mot affiché au-dessus ou à gauche sert désormais de nom.
- Le tableau annonce « 1 000 rangs », avec une espace fine que Nacre ne savait pas lire : toutes les cellules gardaient leur adresse collée au texte.
- « Start » disparaît après le premier tour : un bouton absent est sauté si la case suivante est déjà là.
- « Je continue avec les 9 autres lignes ? » partait au pilote, qui cherchait un bouton à cliquer.

Réussi au quatrième essai complet, après ces corrections : l'épreuve a servi au réglage, elle ne mesure donc pas ce que Nacre fait sur un site inconnu. La main de l'exemple est celle d'un script.

## Relu avant d'envoyer

Juste avant le dernier clic, Nacre relit chaque case. Si l'une ne contient pas ce qu'il voulait y mettre, il n'envoie rien, le dit et laisse le document.

Ce contrôle vient d'un raté. Deux secondes se perdaient après chaque liste : l'app attendait un navigateur que ses propres adresses n'ouvrent jamais. Une fois l'attente retirée, la liste n'avait pas fini de changer au moment de l'envoi, et chaque type de soin était celui du document d'avant. Maintenant la liste doit confirmer son choix, puis tout est relu.

Dans les réglages, « Tâches montrées » liste ce qui est retenu, avec un bouton « Oublier ».

## Sur plusieurs pages

Essai du 27 décembre (Safari, serveur local) : une demande de remboursement en deux pages, avec un vrai champ date, un choix, une liste, un commentaire, une case à cocher, « Envoyer », puis une page « Merci ». Montrée une fois, refaite pour 3 reçus : 4,6 s jusqu'à l'accord, puis 8 s pour finir. **3 lignes sur 3, 18 valeurs sur 18** ; l'ordonnance, qui n'est pas un reçu, est laissée et nommée.

- Chaque page est relue avant de passer à la suivante.
- Un champ date du navigateur est fait de trois nombres : chacun reçoit le curseur, puis ses chiffres. Aucun clic, qui ouvrirait le calendrier par-dessus le formulaire.
- Une case déjà cochée le reste : Nacre retient l'état voulu, pas le clic.
- Le document suivant repart de la première page **dans le même onglet**, et seulement si cet onglet est encore sur ce site.
- Un refus dès la première page est entendu (« Ce soin est trop récent, revenez en juin. ») et les autres documents continuent.

## Les listes des vrais sites

Beaucoup de sites dessinent leurs listes eux-mêmes. macOS les voit, mais appelle le bouton par ce qu'il affiche (« Choisir », puis « Dentiste »). Nacre l'appelle par ce à quoi il sert, reconnaît une entrée à la liste qui la contient, et choisit par l'accessibilité, sans souris.

Essais du 27 décembre, une ligne montrée et trois reçus refaits, en 8,5 à 10,3 s :

| Liste | Reçus refaits justes |
|---|---|
| Bouton et liste (`aria-haspopup="listbox"`) | 3 sur 3 |
| Zone cliquable sans bouton, comme Material UI | 3 sur 3 |
| Choix affiché à côté du champ, comme react-select | 3 sur 3 |
| Champ à suggestions : taper, puis prendre la proposition | 3 sur 3 |

Ces quatre pages sont les nôtres. Sur la page de démonstration de Material UI, la structure est la même et le choix a fonctionné par le même chemin ; sur celle de react-select, seule l'ouverture de la liste a été vérifiée.

- Un champ à suggestions n'accepte que la proposition **exactement** du même nom. Si le site ne la propose pas, rien n'est envoyé : « Pour « IMG_2207.jpg », la case « Praticien » n'a pas pris « Optique Lumen » : je n'ai rien envoyé. » Les autres documents continuent.
- Une liste sans aucune indication pour l'accessibilité reste invisible : Nacre dit qu'il n'a pas compris le clic.

## Un seul oui pour la série

« Envoyer » demande un vrai clic sur « Confirmer » : une voix ou un programme n'y suffit pas. Demandé à chaque document, il cassait la tâche. Nacre le demande donc sur le premier formulaire rempli, et la carte le dit : « Relis le formulaire : ce oui vaut aussi pour les 2 documents suivants. » Deux minutes pour relire ; sans réponse, rien ne part.

Ce oui ne vaut que pour le même bouton de la même page, et le temps de cette série. **Nacre redemande à chaque fois** dès que le bouton, un titre ou une case parle d'argent qui part, de destinataire, de signature, de commande ou de suppression. Vérifié avec une case « IBAN du compte » : trois documents, trois accords.

Dans ces essais, le clic sur « Confirmer » est donné par une étape qui n'existe que dans la version de développement ; l'app installée ne l'a pas.

## Limites connues

- La main des essais est simulée : personne n'a encore montré une tâche en vrai.
- Un site qui vide ses cases tout en refusant n'est remarqué que s'il le dit en mots clairs (« Ce reçu a déjà été remboursé »). Nacre regarde aussitôt, puis juste avant d'envoyer le document suivant ; après le dernier, il attend deux secondes si la page ne confirme rien. Un refus muet, ou affiché plus tard encore, passe inaperçu. Un formulaire qui restait déjà rempli après l'envoi montré n'est pas vérifié.
- Une adresse complétée par le site (« 12 rue des Lilas » devient « 12 rue des Lilas, 37000 Tours ») n’est pas reconnue comme venant du document.
- Les champs heure, mois et semaine du navigateur ne sont pas remplis ; les calendriers faits par le site lui-même n’ont pas été essayés.
- Un geste sur une carte, un dessin ou un bouton sans nom n'est pas retenu ; Nacre dit combien de clics il n'a pas compris.
