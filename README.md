<p align="center"><img src="assets/app_icon.png" alt="" width="96"></p>

<h1 align="center">Nacre</h1>

<p align="center">
  <strong>Demandez, votre Mac le fait. Rien ne part dans le cloud.</strong><br>
  <a href="https://maximedeconinck.github.io/nacre/">Voir la page et les films</a> · <a href="README.en.md">English</a>
</p>

Nacre est un assistant pour Mac qui agit à l’écran : il cherche, compare, recopie, range, remplit. Vous parlez ou vous écrivez, il s’en charge dans vos apps habituelles, et il demande avant d’envoyer, de supprimer ou d’acheter.

Tout tourne sur le Mac, avec trois petits modèles de [Liquid AI](https://www.liquid.ai). Pas de compte, pas d’abonnement.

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
| Énergie pour un tableau de dix films, Mac entier | 0,17 Wh |

Nacre se trompe donc encore souvent sur une demande nouvelle. Les ratés sont écrits avec le reste : [ce que prouvent trois petits modèles](docs/preuve-petits-modeles.md), [sur de vrais sites](docs/vrais-sites.md), [énergie](docs/energie.md), [montrer une fois](docs/montrer-une-fois.md).

Mesuré sur un MacBook Pro M5, 32 Go.

## Qui fait quoi

| | Rôle |
|---|---|
| [d1-2B](https://huggingface.co/LiquidAI/d1-2B-GGUF) | Choisir : l’outil, le bouton, le document, oui ou non |
| [LFM3-1.7B](https://huggingface.co/LiquidAI/LFM3-1.7B-GGUF) | Écrire |
| [LFM3-VL-2B](https://huggingface.co/LiquidAI/LFM3-VL-2B-GGUF) | Regarder les images |
| Le code | Calculer, comparer, vérifier que chaque mot cité est dans la source |

## Essayer

Projet expérimental. Il faut macOS 27, une puce Apple et les outils de Xcode 27. Pas encore d’app signée à télécharger ; pour la construire :

```sh
git clone https://github.com/MaximeDeconinck/nacre && cd nacre
# le moteur llama.cpp, hors du dépôt
mkdir -p models/llama
curl -L https://github.com/ggml-org/llama.cpp/releases/download/b13660/llama-b13660-bin-macos-arm64.tar.gz | tar xz --strip-components 1 -C models/llama
bash scripts/build_nacre.sh --partage   # build/partage/Nacre.dmg
```

Au premier lancement, Nacre télécharge ses modèles (4,9 Go, une fois) et demande les autorisations de macOS : accessibilité, micro, enregistrement de l’écran.

## D’où ça vient

Nacre part de [Skyfall](https://github.com/PycKamil/skyfall), de Kamil Pyć, sous licence MIT : la lecture de l’écran, la boucle d’action et la voix viennent de là. Son historique est conservé ici, et son README est dans [docs/skyfall.md](docs/skyfall.md).

Nacre y ajoute le français, les modèles de Liquid, les documents, les tableaux, les sites et la tâche montrée une fois.

Projet personnel, sans lien avec Skyfall, Liquid AI, OpenAI ni Apple.

## Licence

[MIT](LICENSE). Les modèles et bibliothèques ont les leurs : [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
