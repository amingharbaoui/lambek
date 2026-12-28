# Sources of the learned language files

These files were not written by hand. `tools/Learn-LambekPackWords.ps1` learned them, one per language:

1. The senses a word of the pack is meant in: the WordNet senses its English word and its French word share
   (same part of speech, same type in the pack).
2. The candidates: the words of the language in those senses, in `engine/Lambek/Data/Dictionaries/<language>.dict.gz`
   (sources and licenses in `engine/Lambek/Data/Dictionaries/SOURCES.md`).
3. A candidate is kept only when its first sense in Wiktionary, with the same part of speech, is that English word.

The words the first two sources miss come from orders said in both languages (`Paired` in each file):

4. The examples of tldr-pages that say the same command in English and in the language. The word that opens the order
   is the English verb of the pack when half of its pages open with that verb in English, on three pages or more, and
   WordNet gives both a sense in common; a noun is kept the same way. A verb the dictionary does not have at all is
   kept as it is said, from five pages ("herstart"). The pages of the commands of `bench/phrasings.json` are never read.

The sentences ("detener el servicio nginx", "Welke service?") are made of the verb and the noun most of those pages say,
with the articles, the question words and the word order of the treebanks of the language (`Said` in each file).

Each file says in its `Learned` field which Wiktionary file it was learned from, with its SHA-256.
A file without a `Learned` field is written by hand, and the tool never replaces it.

| Data | License | Files |
|------|---------|-------|
| [Wiktionary](https://en.wiktionary.org), English edition, as [Wiktextract](https://github.com/tatuylonen/wiktextract) reads it ([kaikki.org](https://kaikki.org/dictionary/rawdata.html), Tatu Ylonen, "Wiktextract: Wiktionary as Machine-Readable Structured Data", LREC 2022), downloaded December 2026 | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) and GFDL | `es.json`, `it.json`, `nl.json`, `de.json`, `pt.json` |
| [tldr-pages](https://github.com/tldr-pages/tldr), the pages of every platform at commit fa448cac6e8e2701dcf1ded9c540a15a0b3ba144, tldr-pages contributors | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | the same |
| [Universal Dependencies](https://universaldependencies.org) 2.18, the train files of the treebanks of each language listed in `engine/Lambek/Data/Forms/SOURCES.md` | CC BY 4.0 or CC BY-SA 4.0, as listed there | the same |

| Wiktionary file | SHA-256 |
|-----------------|---------|
| Spanish.jsonl.gz | b25cd18584e510c516e4c9afac42a87e5acfd6bc1a13ea96a94057899521a427 |
| Italian.jsonl.gz | edfb787898b80c6ed20db5601741c8d42ad6f59c1c618e396ab34c702a448b63 |
| Dutch.jsonl.gz | 17499b37f390857aa36aa59cff7370d09158db15b3c09ee2dc9e8d7790c4eb4d |
| German.jsonl.gz | e16ea346863a1d0bc9e0533f83015b3847ec8b0a065ad2620b76a19bb005b520 |
| Portuguese.jsonl.gz | 0db87ddd508032c4e986fe818826801c9b167b2ee4f8315763166f0fa4014480 |
