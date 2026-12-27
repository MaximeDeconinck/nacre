# Sécurité

*[In English](#security-in-english)*

Nacre lit l’écran et agit dessus : voici ce qu’il fait de ce qu’il voit, et ce qui n’est pas encore en place.

## Ce qui n’est pas encore en place

- **L’app n’est ni signée avec un compte développeur Apple, ni vérifiée par Apple.** macOS la bloque donc au premier lancement. L’empreinte SHA-256 du fichier est indiquée avec [chaque version](https://github.com/MaximeDeconinck/nacre/releases) ; pour la comparer : `shasum -a 256 Nacre.dmg`. Autre possibilité : [construire l’app](README.md#construire-depuis-le-code).
- **Pas de mise à jour automatique.** Nacre ne cherche pas de nouvelle version : il faut la télécharger.
- Aucun audit de sécurité extérieur n’a été fait.

## Ce qui sort du Mac

- **Ni l’écran, ni les documents, ni la voix.** Les modèles tournent sur le Mac avec llama.cpp. Ce petit serveur n’écoute que l’adresse locale (`127.0.0.1`), sur un port libre, avec une clé neuve à chaque lancement, et s’arrête avec Nacre.
- **Le téléchargement des modèles**, une fois, depuis Hugging Face. Chaque fichier est contrôlé par l’empreinte SHA-256 inscrite dans [`config/nacre-models.lock`](config/nacre-models.lock).
- **Les sites demandés**, ouverts dans le navigateur habituel. Une recherche envoie ses mots au site où elle est faite, comme à la main.
- Pas de compte, pas de statistiques d’usage.

**L’exception, désactivée au départ : les agents de code.** Réglages › Agents permet à Claude Code, Codex ou Cursor d’utiliser Nacre. Ce qu’un agent lit ainsi à l’écran lui est transmis, et cet agent peut travailler en ligne.

## Ce qui reste sur le Mac

Nacre garde un historique : les demandes, l’app, ce qui a été fait et le résultat. C’est un fichier lisible, `~/Library/Application Support/Skyfall/action-log.jsonl`. Dans les réglages, on peut limiter sa durée, l’effacer ou ne plus rien garder.

## Avant d’agir

- Nacre demande la permission avant d’utiliser une app pour la première fois.
- Envoyer, supprimer, acheter : la confirmation vient d’une règle écrite dans le code, pas de l’avis d’un modèle. Un seul oui peut couvrir une série d’envois demandée d’un coup.
- Le réglage « Ne jamais demander » retire toutes les confirmations. Il est désactivé au départ.
- Une page web peut contenir un texte fait pour tromper un modèle, et les règles peuvent manquer un cas. Rester devant l’écran pour tout ce qui compte.

## Autorisations de macOS

| Autorisation | Pour quoi faire | Sans elle |
|---|---|---|
| Accessibilité | Lire les fenêtres, cliquer, écrire | Nacre ne peut pas agir |
| Enregistrement de l’écran | Regarder une image quand le texte ne suffit pas | Les questions sur une image ne marchent pas |
| Micro | Parler | Écrire les demandes |

## Signaler un problème

[Ouvrir une issue](https://github.com/MaximeDeconinck/nacre/issues). Pour un problème sensible, ne pas donner le détail : demander seulement un contact privé.

---

# Security, in English

Nacre reads the screen and acts on it. This is what it does with what it sees, and what is not in place yet.

**Not in place yet**

- **The app is neither signed with an Apple developer account nor notarized**, so macOS blocks it at first launch. The SHA-256 of the file comes with [each release](https://github.com/MaximeDeconinck/nacre/releases); compare it with `shasum -a 256 Nacre.dmg`, or [build the app yourself](README.en.md#build-from-the-code).
- **No automatic updates.** Nacre does not look for new versions.
- There has been no outside security audit.

**What leaves the Mac**

- **Not the screen, the documents or the voice.** The models run on the Mac with llama.cpp. That small server listens on the local address only (`127.0.0.1`), on a free port, with a new key at each launch, and stops with Nacre.
- **The download of the models**, once, from Hugging Face, each checked against the SHA-256 in [`config/nacre-models.lock`](config/nacre-models.lock).
- **The sites you ask for**, opened in your usual browser. A search sends its words to the site it is made on.
- No account, no usage statistics.
- **One exception, off by default: coding agents.** Settings › Agents lets Claude Code, Codex or Cursor use Nacre. What such an agent reads on the screen is handed to it, and it may work online.

**What stays on the Mac**

Nacre keeps a history of requests, apps, actions and results in a readable file, `~/Library/Application Support/Skyfall/action-log.jsonl`. Settings can limit how long it is kept, clear it or turn it off.

**Before acting**

- Nacre asks before using an app for the first time.
- Sending, deleting, buying: the confirmation comes from a rule in the code, not from a model's opinion. One yes can cover a run of sends asked for at once.
- "Never ask" in Settings removes every confirmation. It is off by default.
- A web page can hold text made to mislead a model, and rules can miss a case. Stay at the screen for anything that matters.

**Reporting a problem**

[Open an issue](https://github.com/MaximeDeconinck/nacre/issues). If it is sensitive, leave the details out and ask for a private contact.
