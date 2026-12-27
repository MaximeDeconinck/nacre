# English exams

Same names and formats as `bench/french`, played with `SURVOLE_TONGUE=english`.
Every person, firm and page is made up, half British, half American.

The sets about papers, tables, forms, pages, texts and everyday requests were written by the author of
the rules they measure: they are for tuning, and their figures say what works
at home, not what a new request would get.

| Files | Played with |
| --- | --- |
| `aiguillage-dev.json`, `aiguillage-gardees.json` | `skyfall bench route --split dev` (or `gardees`, kept aside while tuning) |
| `nombres.json` | `skyfall bench numbers` |
| `formulaires.json` | `skyfall bench forms bench/english/formulaires.json` |
| `pages_tableaux.json` | `skyfall bench tables bench/english/pages_tableaux.json` |
| `plusieurs.json` | `skyfall bench several` (questions about several tabs or quotes) |
| `articles.json`, `pages/` | `skyfall bench articles bench/english/pages` |
| `pile.py` | makes bills and quotes, then `skyfall bench pile FOLDER` |
| `dossier.py` | makes a messy folder of papers, then `skyfall bench papers FOLDER` |
| `outils.json`, `outils2.json` | `skyfall bench french --split outils-dev`, `outils-final`, `outils-neuf`: what goes in which field; `outils-textes --with-model`: what is written |
| `aiguillage-textes.json` | `skyfall bench route --split textes`: changes to a text that is there |
| `quotidien.json` | `skyfall bench french --split relais-quotidien --with-model`: 260 everyday requests, to be read by eye |
| `relais.json`, `relais2.json` | `skyfall bench french --split relais-tout` or `relais-neuf --with-model`: requests through several apps |
| `projets.json` | `skyfall bench french --split relais-projets --with-model` |
| `natifs.json`, `menus-natifs.json` | `skyfall bench french --split relais-menus-seuls-dev` or `-final --with-model`: the menus of the Mac's own apps |
| `fautes.json` | `skyfall bench spelling` |

`aveugle1/` is the first blind exam: written by someone who had not read the code,
played once before any fix. It has since been used for tuning, so its later
figures are no longer blind. Another blind figure needs another exam.
