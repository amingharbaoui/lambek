# Lambek's dictionaries

The `*.dict.gz` files are compiled from free dictionaries by `tools/Build-LambekDictionary.ps1`. The same sources
always give the same files. Each file also names its sources in its first lines (`#source`).

| File | Source | Licence |
| --- | --- | --- |
| `en.dict.gz`, `glosses.dict.gz` | [Open English WordNet 2022](https://en-word.net) | CC BY 4.0 |
| `wordnet.dict.gz` | [Open English WordNet 2022](https://en-word.net) | CC BY 4.0 |
| `wordnet.dict.gz` | [Princeton WordNet 3.1](https://wordnet.princeton.edu) | WordNet License |
| `fr.dict.gz` | WOLF 1.0b, from the Open Multilingual Wordnet 1.4 ([ALMAnaCH](https://almanach.inria.fr)) | CeCILL-C |
| `fr.dict.gz` | Lefff 3.4 ([ALMAnaCH](https://almanach.inria.fr)) | LGPL-LR |
| `es.dict.gz` | [Multilingual Central Repository 3.0](https://adimen.si.ehu.es/web/MCR), from the Open Multilingual Wordnet 1.4 | CC BY 3.0 |
| `it.dict.gz` | [MultiWordNet](https://multiwordnet.fbk.eu), from the Open Multilingual Wordnet 1.4 | CC BY 3.0 |
| `pt.dict.gz` | [OpenWN-PT](https://github.com/own-pt/openWordnet-PT), from the Open Multilingual Wordnet 1.4 | CC BY-SA |
| `nl.dict.gz` | [Open Dutch WordNet](https://github.com/cltl/OpenDutchWordnet), from the Open Multilingual Wordnet 1.4 | CC BY-SA 4.0 |
| `de.dict.gz` | [OdeNet 1.3](https://github.com/hdaSprachtechnologie/odenet) | CC BY-SA 4.0 |
| `de.dict.gz` | [Collaborative Interlingual Index](https://github.com/globalwordnet/cili) | CC BY 4.0 |
| `es`, `it`, `pt`, `nl`, `de` | [UniMorph](https://unimorph.github.io), the forms of the words | CC BY-SA 3.0 |
| `fr.definitions.gz` | [Wiktionnaire](https://fr.wiktionary.org), extracted by [wiktextract](https://kaikki.org/frwiktionary/) (December 2026) | CC BY-SA 4.0 |

Princeton WordNet 3.0 (`index.sense`, WordNet License) is also read while building, only to move WOLF onto the synsets
of Open English WordNet.

The `*.definitions.gz` files are compiled by `tools/Build-LambekDefinitions.ps1`: the definitions of a Wiktionary,
written in the language of its words, kept for the words the lexicon of that language already knows.
