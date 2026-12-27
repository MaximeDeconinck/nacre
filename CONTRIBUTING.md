# Contribuer

*[In English](#contributing-in-english)*

Un bug, une idée, une demande qui rate : [ouvrir une issue](https://github.com/MaximeDeconinck/nacre/issues). Le plus utile est la phrase exacte, l’app où elle a été dite, ce que Nacre a fait et ce qui était attendu. Ne pas joindre de capture qui montre des informations personnelles.

## Construire

Il faut un Mac avec une puce Apple, macOS 27 et Xcode 27. Les commandes sont dans le [README](README.md#construire-depuis-le-code).

## Tester

```sh
cd swift
swift test --no-parallel
```

Les tests n’ont pas besoin des modèles. Compter environ deux minutes, une fois l’app construite. Deux tests de voix sont sautés : leurs fichiers ne sont pas dans le dépôt.

## Proposer du code

- Une pull request par sujet, avec un test qui échoue sans elle.
- Ce qu’une règle peut faire sûrement (compter, comparer, vérifier qu’un mot est bien dans la source) ne se demande pas à un modèle.
- Un modèle choisit ou rédige ; il ne décide jamais seul d’envoyer, de supprimer ou d’acheter.
- Un résultat se mesure sur des demandes jamais vues, ratés compris.
- Pas de donnée personnelle dans le code, les tests ou les captures : ni nom, ni adresse, ni chemin de dossier personnel.

## Où se trouve quoi

| Dossier | Contenu |
|---|---|
| `swift/Sources/SkyfallCore` | Comprendre la demande, les règles, les modèles |
| `swift/Sources/SkyfallSession` | Lire l’écran, agir, vérifier |
| `swift/Sources/SkyfallVoice` | La voix |
| `swift/Sources/SkyfallApp` | L’app : encoche, carte, réglages |
| `swift/Sources/SkyfallOnboarding` | Le premier lancement et le téléchargement des modèles |
| `swift/Sources/SkyfallL10n` | Les textes, par langue |
| `site` | La page |

Les noms « Skyfall » viennent du [projet d’origine](https://github.com/PycKamil/skyfall) de Kamil Pyć. Ce qui concerne aussi Skyfall gagne à être proposé là-bas.

---

# Contributing, in English

A bug, an idea, a request that fails: [open an issue](https://github.com/MaximeDeconinck/nacre/issues) with the exact sentence, the app, what Nacre did and what you expected. Please leave out pictures that show personal information.

**Build:** Apple silicon, macOS 27 and Xcode 27; the commands are in the [README](README.en.md#build-from-the-code).

**Test:** `cd swift && swift test --no-parallel`. The tests do not need the models. Allow about two minutes once the app is built. Two voice tests are skipped, because their files are not in the repository.

**Code:**

- One pull request per subject, with a test that fails without it.
- What a rule can do for certain (count, compare, check that a word is in the source) is not asked of a model.
- A model chooses or writes; it never decides alone to send, delete or buy.
- Results are measured on requests never seen before, failures included.
- No personal data in code, tests or pictures.

The "Skyfall" names come from the [original project](https://github.com/PycKamil/skyfall) by Kamil Pyć. What also concerns Skyfall is best proposed there.
