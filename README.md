<p align="center"><img src="assets/app_icon.png" alt="" width="96"></p>

<h1 align="center">Nacre</h1>

<p align="center">
  <strong>Demandez, votre Mac le fait. Rien ne part dans le cloud.</strong><br>
  <a href="#installer">Installer</a> · <a href="https://maximedeconinck.github.io/nacre/">Voir la page et les films</a> · <a href="README.en.md">English</a>
</p>

Nacre est un assistant pour Mac qui agit à l’écran : il cherche, compare, recopie, range, remplit. Vous parlez ou vous écrivez, il s’en charge dans vos apps habituelles, et il demande avant d’envoyer, de supprimer ou d’acheter.

Tout tourne sur le Mac, avec trois petits modèles de [Liquid AI](https://www.liquid.ai). Pas de compte, pas d’abonnement.

## Installer

**[Télécharger Nacre.dmg](https://github.com/MaximeDeconinck/nacre/releases/latest/download/Nacre.dmg)** (22 Mo). Il faut un Mac avec une puce Apple, macOS 27 et 6 Go libres.

1. Ouvrir le fichier et faire glisser Nacre dans Applications.
2. Ouvrir Nacre. L’app n’est pas encore vérifiée par Apple : macOS la bloque la première fois. Dans Réglages Système › Confidentialité et sécurité, cliquer sur « Ouvrir quand même ».
3. Suivre le guide : Nacre télécharge ses modèles (4,9 Go, une seule fois) et demande les autorisations de macOS.
4. Maintenir `⌥ option` + `espace`, parler, relâcher.

C’est un projet expérimental.

### Construire depuis le code

Il faut Xcode 27, sur un Mac avec une puce Apple et macOS 27.

```sh
git clone https://github.com/MaximeDeconinck/nacre
cd nacre
bash scripts/build_nacre.sh --partage
open build/partage/Nacre.dmg
```

Le script télécharge le moteur [llama.cpp](https://github.com/ggml-org/llama.cpp) (18 Mo), contrôle son empreinte, construit l’app et la range dans `build/partage/Nacre.dmg`. Construite sur votre Mac, elle s’ouvre sans avertissement.

## Quelques demandes

- « Cherche le prix de chaque jeu sur Vinted »
- « Complète ce tableau avec le réalisateur, l’année de sortie et la durée »
- « Fais un tableau de toutes ces factures »
- « Remplis ce dossier avec mes documents »
- « Regarde, je te montre comment faire », puis Nacre continue seul

## Ce qui est mesuré

| | Résultat |
|---|---|
| Demandes jamais vues, dans de vraies apps, une seule tentative | 118 réussies sur 206 (57 %) |
| La plus récente de ces cinq séries | 28 sur 42 (67 %), 2,8 s de médiane |
| Cases de tableaux jamais essayés, remplies depuis Wikipédia | 139 justes sur 184 (76 %) |

Nacre se trompe donc encore souvent sur une demande nouvelle. Les ratés sont écrits avec le reste : [ce que prouvent trois petits modèles](docs/preuve-petits-modeles.md), [sur de vrais sites](docs/vrais-sites.md), [montrer une fois](docs/montrer-une-fois.md).

Mesuré sur un MacBook Pro M5, 32 Go.

## Qui fait quoi

| | Rôle |
|---|---|
| [d1-2B](https://huggingface.co/LiquidAI/d1-2B-GGUF) | Choisir : l’outil, le bouton, le document, oui ou non |
| [LFM3-1.7B](https://huggingface.co/LiquidAI/LFM3-1.7B-GGUF) | Écrire |
| [LFM3-VL-2B](https://huggingface.co/LiquidAI/LFM3-VL-2B-GGUF) | Regarder les images |
| Le code | Calculer, comparer, vérifier que chaque mot cité est dans la source |

## D’où ça vient

Nacre part de [Skyfall](https://github.com/PycKamil/skyfall), de Kamil Pyć, sous licence MIT : la lecture de l’écran, la boucle d’action et la voix viennent de là. Son historique est conservé ici, et son README est dans [docs/skyfall.md](docs/skyfall.md).

Nacre y ajoute le français, les modèles de Liquid, les documents, les tableaux, les sites et la tâche montrée une fois.

Projet personnel, sans lien avec Skyfall, Liquid AI, OpenAI ni Apple.

## Licence

[MIT](LICENSE). Les modèles et bibliothèques ont les leurs : [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
