# How Lambek reads the forms of words

The `<language>.forms.gz` files are what Lambek learned of the forms of words, made by `tools/Build-LambekForms.ps1`:
the rules of form that lead from a word to its lemma, two perceptrons in integers (one says the part of speech and the
features of a word, the other which rule of form to apply), the words seen, how written text is cut into words, and the
paradigms: the forms each lemma was seen with, by part of speech and features. With the paradigms Lambek says words as
well as it reads them (`Inflect`: "prendre", second person plural, is "prenez"), says by analogy the forms it never saw
("réussir": "réussissez", from the verbs seen that change as it does), and finds what a word never seen may be by saying
it again (`Analyze`: "aboient" is "aboyer", since "aboyer" said in the third person plural gives back "aboient").
No dictionary written by hand is read to make them or to use them.

Learned from the train and dev files of treebanks of Universal Dependencies, release 2.18: for French, written French
(GSD) and spoken French (ParisStories, Rhapsodie), where people say tu and ask questions; for the other languages, all
their treebanks of a free licence (no NC licence) that annotate their words in full:

| Treebank | Licence | Sentences | Words |
| --- | --- | --- | --- |
| [UD French-GSD](https://github.com/UniversalDependencies/UD_French-GSD) | CC BY-SA 4.0 | 15 926 | 390 368 |
| [UD French-ParisStories](https://github.com/UniversalDependencies/UD_French-ParisStories) | CC BY-SA 4.0 | 2 079 | 32 514 |
| [UD French-Rhapsodie](https://github.com/UniversalDependencies/UD_French-Rhapsodie) | CC BY-SA 4.0 | 2 369 | 32 045 |
| [UD English-EWT](https://github.com/UniversalDependencies/UD_English-EWT) | CC BY-SA 4.0 | 14 545 | 229 726 |
| [UD German-GSD](https://github.com/UniversalDependencies/UD_German-GSD) | CC BY-SA 4.0 | 14 612 | 276 257 |
| [UD Spanish-AnCora](https://github.com/UniversalDependencies/UD_Spanish-AnCora) | CC BY 4.0 | 15 941 | 506 515 |
| [UD Spanish-GSD](https://github.com/UniversalDependencies/UD_Spanish-GSD) | CC BY-SA 4.0 | 15 586 | 419 478 |
| [UD Dutch-Alpino](https://github.com/UniversalDependencies/UD_Dutch-Alpino) | CC BY-SA 4.0 | 13 007 | 197 568 |
| [UD Dutch-LassySmall](https://github.com/UniversalDependencies/UD_Dutch-LassySmall) | CC BY-SA 4.0 | 15 359 | 268 070 |
| [UD Portuguese-Bosque](https://github.com/UniversalDependencies/UD_Portuguese-Bosque) | CC BY-SA 4.0 | 8 190 | 200 223 |
| [UD Portuguese-PetroGold](https://github.com/UniversalDependencies/UD_Portuguese-PetroGold) | CC BY-SA 4.0 | 7 907 | 220 982 |
| [UD Portuguese-Porttinari](https://github.com/UniversalDependencies/UD_Portuguese-Porttinari) | CC BY 4.0 | 6 735 | 134 500 |
| [UD Portuguese-DANTEStocks](https://github.com/UniversalDependencies/UD_Portuguese-DANTEStocks) | CC BY 4.0 | 3 541 | 70 937 |
| [UD Italian-MarkIT](https://github.com/UniversalDependencies/UD_Italian-MarkIT) | CC BY 4.0 | 952 | 30 292 |
| [UD Italian-TWITTIRO](https://github.com/UniversalDependencies/UD_Italian-TWITTIRO) | CC BY-SA 4.0 | 1 282 | 26 626 |
| [UD Italian-ParlaMint](https://github.com/UniversalDependencies/UD_Italian-ParlaMint) | CC BY-SA 4.0 | 326 | 10 026 |

As models learned from these treebanks, they are shared under CC BY-SA 4.0, with credit to the authors of the
treebanks as given in their READMEs. Measured on the test files of the same treebanks, never learned from (`bench/forms`,
`Invoke-LambekFormBenchmark`), and on the test file of PUD, a treebank of the same sentences in every language
(CC BY-SA 3.0), read to measure only. A treebank is added only when no test file falls with it:

| Model | Part of speech | All tags | Lemma | Lemma of the words never seen |
| --- | --- | --- | --- | --- |
| German, GSD test / PUD | 94.02 % / 90.68 % | 81.33 % / 62.67 % | 96.69 % / 96.48 % | 82.93 % / 85.55 % |
| Spanish, AnCora test / GSD test / PUD | 97.44 % / 93.70 % / 92.96 % | 95.21 % / 90.49 % / 79.60 % | 98.83 % / 96.29 % / 95.92 % | 89.83 % / 82.95 % / 87.85 % |
| Dutch, Alpino test / LassySmall test | 95.40 % / 95.57 % | 92.78 % / 92.90 % | 93.87 % / 94.32 % | 55.64 % / 65.18 % |
| Portuguese, Bosque test / PetroGold test / PUD | 94.59 % / 97.73 % / 92.52 % | 90.15 % / 95.76 % / 60.00 % | 97.33 % / 98.96 % / 78.12 % | 88.43 % / 89.77 % / 70.33 % |
| Italian, MarkIT test / ParlaMint test / PUD | 93.65 % / 95.16 % / 91.02 % | 87.08 % / 89.64 % / 56.51 % | 86.42 % / 96.84 % / 94.38 % | 84.04 % / 83.88 % / 84.36 % |

Set aside, measured: French-ALTS (the ALTS test rises, Rhapsodie falls: all tags 92.45 % → 92.09 %); English-ATIS (the
ATIS test rises, 56.47 % → 83.74 % of all tags, but EWT, CTeTex, Pronouns and LittlePrince fall); German-HDT (one pass
over it took 94 minutes on two cores, ten passes are needed, and it annotates features otherwise than GSD). Set aside
unread: the treebanks that leave out the words, the lemmas or the features of most of their words (English-GUMReddit,
whose words are to be put back from Reddit, English-ESLSpok, English-CHILDES; Portuguese-GSD leaves out the features
of 77 % of its words and the lemmas of 18 %); `tools/Build-LambekForms.ps1` refuses a file that leaves out those of
more than nine words in ten. The great treebanks of Italian (ISDT, VIT, PoSTWITA) are under an NC licence: never
learned from, so the Italian model is small. A word's ends never cut a character in two: the emoji of
Portuguese-DANTEStocks would otherwise have given two halves written alike.

Tried and set aside (step 4.5): reading the tags of a whole sentence at once, by a beam over the tags (3 and 6
readings kept), instead of word after word. The perceptron learned word after word, and the beam read a little worse
(French GSD, all tags: 95.07 % word after word, 95.06 % and 95.01 % with the beam; English EWT: 93.16 %, 92.99 %).

## Italian sentences confirmed by English (tried, set aside)

The Italian treebanks free to learn from are small (66 944 words). `tools/Build-LambekForms.ps1 -English -Translated`
(`Native/Projection.cs`) also teaches the tagger sentences translated from English, as many words of them as the
treebanks have; tried on Italian, with 9 604 of the Italian sentences of Tatoeba (the English-Italian pairs listed under
"Words of logic and copulas", CC BY 2.0 FR), 66 942 words, chosen so, never by hand:

- the model of the treebanks alone, with the Italian lexicon, reads the Italian side, and the English model the English
  side; their words are aligned by IBM Model 1 both ways (`Native/Aligner.cs`; Brown et al. 1993), a link kept where
  each word is the other's best;
- the part of speech of an English word is believed of the word it is aligned with as often as the words the treebanks
  saw with one part of speech carry it over right, learned on the same pairs: PUNCT 100 %, DET 98 %, ADP 95 %, NOUN
  90 %, VERB 86 %, PRON 78 %, ADJ 75 %, AUX 69 %, PROPN 43 %, INTJ 17 %, SCONJ 11 %, PART 0 %;
- a sentence is kept when every word carried over by a part of speech believed 60 % of the time agrees with the model,
  or, believed 90 % of the time, is set right by a tag the treebanks or the lexicon give the word; when every word the
  treebanks never met is carried over, or read as the lexicon reads it; and when it has one such word (Yarowsky & Ngai
  2001, Das & Petrov 2011, Tackstrom et al. 2013): 96 756 of 483 415 pairs, the first of them taught, in the order of
  the file;
- they teach the tags of words in context only, after the treebanks in each pass: the words known, their lemmas and
  their rules of form are the treebanks'.

How many to teach was measured on the dev files of ISDT and VIT (CC BY-NC-SA, read to measure only, never learned from):
all tags 87.64 % → 88.22 % and 84.18 % → 84.88 %. 30 000 sentences and all of them read worse than 10 000 (the short
sentences of Tatoeba then weigh more than the treebanks), and sentences chosen for their new words read no better. On
the test files:

| Test file | Part of speech | All tags | Lemma |
| --- | --- | --- | --- |
| MarkIT | 94.07 % → 94.09 % | 87.16 % → 86.47 % | 86.79 % → 86.83 % |
| ParlaMint | 95.52 % → 95.62 % | 89.71 % → 90.60 % | 97.21 % → 97.21 % |
| TWITTIRO | 92.14 % → 92.47 % | 88.00 % → 88.31 % | 92.51 % → 92.27 % |
| PUD | 91.77 % → 91.80 % | 56.69 % → 56.45 % | 95.04 % → 94.97 % |
| VALICO | 91.94 % → 92.39 % | 86.47 % → 87.01 % | 85.92 % → 86.04 % |

The features of MarkIT fall (90.03 % → 89.27 %): its words are mostly those of the treebanks, and the sentences of
Tatoeba draw the tagger to their own. And Lambek reasons worse in Italian (`bench/reasoning.json`, test: 10 of 11 → 9
of 11), its other benches the same: "uccello" in "nessun uccello è un pesce" is read as a verb, "uccellare". So
`it.forms.gz` is the model of the treebanks alone, and the tool is kept for a projection from more languages than
English, measured on the same benches.

## Words learned from plain text (step 4.6)

`fr.learned.gz` and `en.learned.gz` are the notebooks of the words Lambek learned on its own, made by
`tools/Learn-LambekWords.ps1` from the plain texts of `tools/corpus.json` (downloaded by `tools/Get-LambekCorpus.ps1`
into a folder outside the repository: the texts themselves are never kept here). Every sentence is read with the forms
model above; a word the treebanks never had is written down only when it was met in at least three sentences, read as
the same part of speech and lemma in most of them (60 %), seldom with a capital (no name), and its lemma is sure: a lemma
of the treebanks, a lemma two of its forms lead to, or one found again by saying the word (`Analyze`). A lemma that is no
word of the texts ("éteigner") is made up and refused. A noun takes the gender the treebanks give its lemma, else the one
the determiners before its forms give ("une étagère"), when two in three of them agree. Nothing is learned from what
Lambek itself says.

A notebook is written only when it earns its place: the forms models are measured with it and without it on treebanks
they never learned from (the test files of `bench/forms`, UD French-FQB and French-Sequoia), and on the conjugations of
UniMorph for the verbs met in the texts; when a figure falls, the notebook is refused. Each notebook is plain text
(gzip), one word a line, with how often it was met, in how many sentences it was read so, why it was kept, and where it
was met. Its first line names the files it was learned from, with their SHA-256.

| Source | Language | Licence | Credit |
| --- | --- | --- | --- |
| [Tatoeba](https://tatoeba.org) sentences | fr, en | CC BY 2.0 FR | The contributors of Tatoeba |
| [Leipzig Corpora Collection](https://wortschatz.uni-leipzig.de), news 2023, 1M sentences | fr, en | CC BY | Universität Leipzig |
| [Mozilla Common Voice](https://commonvoice.mozilla.org), sentence collector | fr, en | CC0 | The contributors of Common Voice |
| [Project Gutenberg](https://www.gutenberg.org): Madame Bovary, Les misérables (I-V), Le comte de Monte-Cristo (I), Notre-Dame de Paris, Voyage au centre de la Terre, Vingt mille lieues sous les mers | fr | Public domain | Project Gutenberg |
| [Project Gutenberg](https://www.gutenberg.org): Alice's Adventures in Wonderland, Pride and Prejudice, The Adventures of Sherlock Holmes, Moby Dick, The Adventures of Tom Sawyer, Adventures of Huckleberry Finn, Frankenstein, A Tale of Two Cities | en | Public domain | Project Gutenberg |

Judges, read to measure only: [UD French-FQB](https://github.com/UniversalDependencies/UD_French-FQB) and
[UD French-Sequoia](https://github.com/UniversalDependencies/UD_French-Sequoia) r2.18 (LGPL-LR), and
[UniMorph](https://unimorph.github.io) French and English (CC BY-SA 3.0).

What the notebooks hold and what they gave, measured when they were written (before → with the notebook):

| | French | English |
| --- | --- | --- |
| Sentences read, words read | 1 892 508, 32.9 million | 3 141 940, 43.1 million |
| Words written down | 43 025 | 39 835 |
| GSD / EWT test: lemma of the words never seen | 85.89 % → 87.53 % | 79.34 % → 80.61 % |
| GSD / EWT test: part of speech of the words never seen | 90.59 % → 91.62 % | 83.32 % → 83.50 % |
| GSD / EWT test: saying the words never seen | 95.20 % → 95.76 % | 94.72 % → 96.01 % |
| ParisStories test: lemma, saying the words never seen | 87.32 % → 89.20 %, 88.36 % → 90.52 % | |
| Sequoia test: lemma of the words never seen | 88.21 % → 89.74 % | |
| UniMorph, verbs met in the texts, lemma never in the treebanks | 93.37 % → 94.94 % | 85.89 % → 90.92 % |

No figure fell. The texts are read again with `tools/Learn-LambekWords.ps1` (French: 22 minutes, English: 19, on a
cloud machine of two cores); a text that changed since gives another notebook, measured the same way.

## Words of logic and copulas (step 3)

The `<language>.logic` files are the words of logic of each language, the words that say of how many things a sentence
is (`all`: "tous", "chaque"; `some`: "certains"; `no`: "aucun"), its copulas, the verbs that only join ("être",
"be"), its words that say not, ask which one, say a doubt or leave something out, made by
`tools/Learn-LambekLogicWords.ps1`. Nothing is written by hand: the reader of general rules
(`Read-LambekCategoryTagged`) reads a sentence by the tags of its words and these words only, the same in every language.

- The copulas are the lemmas the treebanks of the language tag with the relation `cop`, those of at least a tenth of
  them all (the train files of the treebanks of its forms model; UD French-GSD for French).
- The article of a negation, from the same treebanks: among the indefinite articles of objects, the one at least four
  times more often after a word tagged `Polarity=Neg` than in sentences with none ("n'a pas de poils"), and the first
  letters before which it is cut ("pas d'ailes"). French learns "de" (72 of 252 objects after a negation); the other
  languages learn none, their negation keeps its article ("does not have a tail").
- For English, the words of logic are those UD English-EWT tags `PronType=Tot`, `PronType=Ind` or `PronType=Neg`.
- For another language, they are learned from sentences translated from and to English: both sides are read by the
  forms models, and a word the treebanks of the language saw as a determiner or a pronoun takes a kind when it is met
  in at least 20 pairs with that kind on the English side, and with it in most of the pairs it is met in (sentences of
  at most 12 words). Under a negation, the English side says none for "some" and for "a": "I don't have anything" is
  "non ho niente", "a bee is not a bird" is "eine Biene ist kein Vogel" (not at least one is none). Counts only, in
  integers.
- The word that asks who (`who`), the same way: the English side asks it with a pronoun tagged `PronType=Int` said
  "who" (English is the side every pair is read by). German learns "wer" and "wem", Spanish "quién" and "quiénes",
  Dutch "wie", Portuguese "quem", Italian "chi"; the reader of general rules reads "wer ist ein Tier?" with it. French
  and English keep the patterns written for them.
- The words that say not (`not`), which the guards read (a request said not is never acted on) and the router of acts
  reads as small words of their language. For a language other than English, from the same pairs: the English side is
  denied when its model reads a word `Polarity=Neg` or `PronType=Neg` ("not", "n't", "never", "nothing"). A word of the
  other language says not when its model reads it as a word of grammar (adverb, particle, pronoun, determiner) in nine
  of ten of the pairs it is met in, and it is met with a denied English side in at least 20 pairs, two thirds of those
  where it is met, counted only where no word taken before is (taken from the most met down): "gar" of "gar nicht" and
  "besonders" of "nicht besonders" are met beside "nicht", and are left out. A word met in two thirds of its pairs with
  an English word that says not by itself (not "not": "never", "nothing", "nobody", "no") says not too: "jamais", met
  mostly beside "ne", still says not alone. French learns "pas", "ne", "n'", "jamais", "non", "rien"; German "nicht",
  "kein", "nie", "nichts", "niemand"...; Dutch "niet", "geen", "nooit", "niets", "niks"; Spanish "no", "nunca", "nada",
  "nadie", "tampoco"; Italian "non", "niente", "nulla", "nessuno", "neanche"; Portuguese "não", "nunca", "nada",
  "ninguém". For English, the words of the text of UD English-EWT as Lambek cuts them, met inside a word tagged so in
  two thirds of the times they are met: "not", "never", "don" and "t" ("don't"), "dont", "cannot", "didn"...
- The words that ask which one (`which`): the words the treebanks of the language tag as a determiner that asks
  (`PronType=Int`): "quel", "which", "welche", "welk", "quale", "qual". One written without its accents as a word that
  does not ask is left out: Spanish "qué" is written "que", mostly said "that".
- The words that say a doubt (`doubt`: "peut-être", "vielleicht"), which make Lambek ask before it acts, and those that
  leave something out (`except`: "sauf", "ohne"), read as the exceptions of a request. No treebank tags them, so a few
  English words say them, the only words written, once, in the tool: "maybe", "perhaps", "probably", "possibly";
  "except", "excluding", "without" ("besides" mostly says "moreover", "apart" also "tell apart"). For each of those
  English words, every word of the other language at least half as tied to it as the most tied (Dice: twice the pairs
  they are met in together over the pairs each is met in), read as a word of grammar in most of its pairs or two or
  three words one after the other ("tal vez", "a lo mejor"), met with it in at least 20 pairs and in at least a tenth
  of the pairs it is met in: French learns "peut-être", "probablement", "sauf", "sans" ("sauf" is met with "except" in
  a third of its pairs, also "all but").

| Pairs | Licence | Pairs read |
| --- | --- | --- |
| [Tatoeba](https://tatoeba.org), release v2023-04-12 of [OPUS](https://opus.nlpl.eu/Tatoeba.php), English-French | [CC BY 2.0 FR](https://creativecommons.org/licenses/by/2.0/fr/) | 275 413 |
| Tatoeba, the same release, English-German | CC BY 2.0 FR | 322 413 |
| Tatoeba, the same release, English-Spanish | CC BY 2.0 FR | 222 073 |
| Tatoeba, the same release, English-Dutch | CC BY 2.0 FR | 79 548 |
| Tatoeba, the same release, English-Portuguese | CC BY 2.0 FR | 227 657 |
| Tatoeba, the same release, English-Italian | CC BY 2.0 FR | 502 269 |

The sentences of Tatoeba are by its contributors (see https://tatoeba.org/eng/terms_of_use); the pairs are not kept
here, only the words learned from them, with the counts they were learned with and the SHA-256 of the files read, in
the first line of each file. As in the treebanks, the English side anchors what a word means: "another" and "such" are
tagged PronType=Ind in English-EWT, so "autre" and "telle" are learned as words of `some`.

## Words of number (`<language>.numbers`)

The words that say a number ("deux" 2, "septante" 70, "hundred" 100), made by `tools/Learn-LambekNumberWords.ps1` from
the spellout rules of [Unicode CLDR](https://cldr.unicode.org) ([Unicode License](https://www.unicode.org/license.txt)),
as ICU, the library of Unicode that Windows and .NET carry, writes them (ICU 74.2): every cardinal rule set of the
language and of each place CLDR writes otherwise ("pt_PT" "dezasseis", "fr_BE" "septante"), for 2 to 20, the tens to
90, 100 and 1000. For 100 and 1000, the last word written and the one written before another number ("ciento" of
"ciento uno"). A word its treebanks mostly read as another thing than a number (NUM) is left out: Italian "sei" is
mostly "you are" (12 of 15). The first line of each file names the rule sets read and the SHA-256 of the treebanks.

## Ending of a word of manner (`<language>.manner`)

The ending that makes a word of manner from a word that describes ("rapide", "rapidement"), made by
`tools/Learn-LambekMannerSuffix.ps1`: each adverb of the treebanks cut two to six letters from its end, after its third
letter; when what is before the cut is an adjective of the treebanks, the ending counts. The ending counted most is
kept when it makes at least a tenth of the adverbs: French "ment" (249 of 555), English "ly", Spanish, Italian and
Portuguese "mente". German and Dutch adverbs are mostly their adjectives: none.

## The subject left unsaid (`<language>.subject`)

The `<language>.subject` files say whether a language leaves out the one a sentence is about ("¿ladra?", "abbaia?",
"late?": "does it bark?"), made by `tools/Learn-LambekSubject.ps1` from the treebanks of the language, nothing written by
hand. Every main clause (relation `root`) whose verb is conjugated (`VerbForm=Fin`) and said neither by the speaker nor
to the listener (no `Person=1`, `Person=2`, `Mood=Imp`) is counted, and so is every one with no subject (no child
`nsubj`, `csubj` or `expl` of the head of the clause, with any subtype; the head of "es un perro" is "perro", which the
copula joins). Counts only, in integers.

| Language | Treebanks (train files, UD 2.18) | Main clauses | No subject |
| --- | --- | --- | --- |
| French | GSD | 13 218 | 14 (0.1 %) |
| English | EWT | 6 374 | 92 (1.4 %) |
| German | GSD | 12 778 | 247 (1.9 %) |
| Dutch | Alpino, LassySmall | 21 367 | 369 (1.7 %) |
| Spanish | AnCora, GSD | 26 048 | 4 761 (18.3 %) |
| Portuguese | Bosque, PetroGold, Porttinari, DANTEStocks | 18 324 | 2 034 (11.1 %) |
| Italian | MarkIT, TWITTIRO, ParlaMint | 1 481 | 248 (16.7 %) |

A language leaves the subject out when at least one such clause in twenty has none (`Get-LambekSubjectDropped`): the
languages that write it stay under one in fifty, those that leave it out are over one in ten, nothing in between. Only
there does the reader of general rules take a question that names nobody as asked of the one told of last ("Rex es un
perro" → "¿ladra?" is asked of Rex), or of each one of the group told together last when the verb is plural. The
treebanks are those of `<language>.logic`, the same files, the same hashes (written in the first line of each file).

## The contraries (`<language>.antonyms`)

Learned by `tools/Learn-LambekAntonyms.ps1`, nothing written by hand. Two sources that do not come from each other must
both say that two adjectives are contraries:

- Wiktionary (English edition, read by Wiktextract, kaikki.org; CC BY-SA 4.0 and GFDL): the antonyms of each adjective
  of the language;
- the wordnet of the language (`engine/Lambek/Data/Dictionaries`): the members of the meanings an adjective's meanings
  are the antonym of; or, for a word the wordnet of the language says nothing of (the Dutch wordnet has no "klein"),
  the Open English WordNet 2022 read through the English word met the most often where the language says the word in
  the sentences of Tatoeba translated from English (OPUS v2023-04-12, CC BY 2.0 FR), among the words the English
  treebanks tag as adjectives ("klein": "small", "groot": "big").

A word keeps its contraries only when they are all of one meaning ("small": "big" and "large"); a word of contraries of
different meanings keeps none ("short": "long" and "tall"; German "kurz": "weit" and "lang"), as one of them would be
wrong where the other is meant. Each file names its sources in its first lines.

## The words for remote, local and other (`<language>.places`)

Learned by `tools/Learn-LambekPlaceWords.ps1`, nothing written by hand, from the examples of
[tldr-pages](https://github.com/tldr-pages/tldr) (commit fa448cac6e8e2701dcf1ded9c540a15a0b3ba144, tldr-pages
contributors, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)) that say the same command in English and in
the language. They are added to those of the dictionaries: the Dutch wordnet has no adjectives. A word read as an
adjective or a determiner is kept when at least three pages say it where English says "remote", "local", "other" or
"another", and when these are at least half of all the pages that say it. Each line gives the word, those pages and all
its pages. The commands of `bench/phrasings.json` are never read.

## The dialogues learned (`<language>.dialogue.json`)

German, Spanish, Dutch, Portuguese and Italian have no dialogue written for them: Lambek learned the one it reasons
with (`tools/Learn-LambekDialogue.ps1`, Native/DialogueWords.cs), nothing in it written by hand.

- The small words, from the tags of the forms model of the language (the articles are the words most often tagged DET
  with PronType=Art, the speaker the pronouns tagged Person=1 and Number=Sing...), kept only when said at least 100
  times in the sentences of the language in Tatoeba, so that a word of another language quoted in its treebanks ("the"
  in German) is not one of them. Where a language does not tag the number of its pronouns (Dutch), the speaker is the
  pronoun of the first person met more with "I" or "me" than with "we" or "us" in the translated sentences.
- The word that says whose ("von", "de", "van", "di"): the preposition met the most often where English says "of".
- What it answers: the sentences Tatoeba gives for "Yes.", "No.", "I don't know." and "I understand." ("Ja.", "Nein.",
  "Ich weiß nicht.", "Ich verstehe."), and for "That can't be true." (or "That cannot be true."), said before
  sentences told that cannot all be true ("Das kann nicht wahr sein."); among several, the one whose rarest word the language says the most, then the
  one it says most often. Short answers, with what they rest on after them: a sentence not in the translated
  sentences is not said.
- The words that take back what was told: the sentences Tatoeba gives for "No." and "I was wrong.", and the words
  (one to three) the language opens a sentence with where English opens it with "Actually", met there at least three
  times and in sentences they open at least as often as the root of how many sentences they open, a word added to a
  shorter run kept only when met there nearly as often ("eigentlich", "eigenlijk", "in realtà", "en realidad", "de
  hecho", "na verdade"; at most two). These last take back what was told with or without a comma after them.
- How it says that one is of a kind: the form of the copula found after a name where English says "<name> is a ...".
- The adjectives said in their comparative by themselves ("maior", "migliore": Comparing.Comparatives): the words
  its treebanks tag as adjectives met just before the word for "than", with no word for "more" or "less" before them,
  in the sentences of Tatoeba where English says one of its comparatives just before "than", each met five times.
- The words that say something is there, at the head of a sentence and before how many ("es gibt", "hay", "ci sono",
  "er zijn": General.Exist): the run of one to three words met the most often where English says "there is", and
  where it says "there are" (LambekDialogueWords.AlignedRun). The words that ask how many ("wie viele", "cuantos":
  General.HowMany): the run met the most often where English says "how many", with the forms that begin as its last
  word does but for its last two letters and that its treebanks tag as words that ask, of more than one ("cuantas"
  with "cuantos", "quante" with "quanti").
- The words that say whose (General.Owners): the words its treebanks tag most often as determiners that say whose
  (Poss=Yes); where none is tagged so, the pronouns that say whose (Dutch "mijn", "jouw"), which are said before a noun
  as the others are (added to General.Determiners). Those that say the one who speaks has it ("mein", "mio":
  General.Mine): the forms of the one met the most often where English says "my", among the owners, with the same lemma;
  those that say the one spoken to has it ("deinen", "tuo": General.Yours), the same where English says "your" (added
  on 5 December 2026 with that one step of tools/Learn-LambekDialogue.ps1, the rest of the files unchanged).
- The verbs said to the one spoken to and by the one who speaks, with the word they are said after ("je hebt", "voce
  tem": General.Addressed; "ik heb", "eu tenho": General.Speaking): in the translated sentences where English opens
  with "you" (with "I"), the first word one of the words learned for him (for the speaker), read as a subject and of
  one, and the next a verb its forms model reads as conjugated and not of several; for each verb and tense
  ("hebben|Pres"), the pair met the most often, at least twice. What Lambek says back to the user with a verb its
  treebanks never tagged for the person (Dutch) or never saw for him ("voce tem"), and reads back as said by him
  (added on 6 December 2026 with that one step of tools/Learn-LambekDialogue.ps1, the rest of the files unchanged).
- The word that asks where ("waar", "wo", "donde", "dove", "onde": AskWhere): the one met the most often where English
  says "where", among the words its treebanks tag as adverbs or pronouns (LambekDialogueWords.Aligned, at least 20
  pairs of at most 12 words) (added on 7 December 2026 with that one step of tools/Learn-LambekDialogue.ps1, the rest
  of the files unchanged).
- The word that asks what ("wat", "was", "que", "cosa": AskWhat): the one met the most often where English says
  "what", among the words its treebanks tag as pronouns, the same way (added on 8 December 2026 with that one step of
  tools/Learn-LambekDialogue.ps1, the rest of the files unchanged).
- The verb that says one has something ("haben", "tener", "avere", "ter", "hebben": Problems.Have): the one met the
  most often where English says "have", among the words its treebanks tag as verbs or as verbs that help, kept as its
  lemma.
- The verb that asks to forget a thing told ("vergessen", "olvidar", "dimenticare", "esquecer", "vergeten"): from the
  dictionaries of the languages (`Data/Dictionaries`, whose senses are shared through the Collaborative Interlingual
  Index), the one-word verb that shares the most senses with English "forget"; of several, the one said the most often
  in the sentences of the language in Tatoeba. Its forms are read with the forms model or the dictionary of the
  language ("vergiss": vergessen).

From the same pairs of Tatoeba (release v2023-04-12 of OPUS, CC BY 2.0 FR) and the same treebanks as the forms models
and the words of logic above. What the dialogue of French or English says that these cannot say yet (the times, the
counts, "pourquoi", what is imagined) is not said in these languages.

## The lexicons (`<language>.lexicon.gz`)

The words of each language as Wiktionary says them, to read the words its treebanks never met ("abbaia" is
"abbaiare", "frisst" is "fressen", "pesce" a noun): `tools/Learn-LambekLexicon.ps1`, Native/Lexicon.cs. Nothing in
them is written by hand.

| Source | Licence | Words read |
| --- | --- | --- |
| [Wiktionary](https://en.wiktionary.org), English edition, dump of 1 October 2026, as [Wiktextract](https://github.com/tatuylonen/wiktextract) reads it ([kaikki.org](https://kaikki.org/dictionary/rawdata.html), Tatu Ylonen, "Wiktextract: Wiktionary as Machine-Readable Structured Data", LREC 2022) | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) and GFDL | French 929 177, English 1 784 859, German 2 074 714, Spanish 2 564 888, Dutch 539 773, Portuguese 1 050 719, Italian 1 610 372 |

- How the names of Wiktionary turn into the tags of the treebanks is learned once for every language, from the words
  Wiktionary and the treebanks of the forms models both have: a part of speech of Wiktionary is the UPOS most of its
  words are tagged with ("noun" NOUN, "verb" VERB, "name" PROPN...); a tag is the one feature that tells its words apart
  the most, met with nine in ten of them and at most half as often without it, learned from the forms Wiktionary gives
  one reading of ("plural" Number=Plur, "first-person" Person=1, "future" Tense=Fut...); a tag that is no feature is kept
  when most of its words are the forms of the lemma it gives them ("form-of"), and a word with any other tag is left
  out ("diminutive": another word).
- A word is kept when its language is seen written so in its sentences of Tatoeba (above): French 33 243 forms, English
  26 585, German 38 061, Spanish 30 668, Dutch 15 251, Portuguese 32 003, Italian 31 307.
- When the forms model reads a word as one of the parts of speech the lexicon gives it, the word takes the lemma the
  lexicon gives it if the treebanks never met it: a word they met keeps its lemma unless they met that very word more
  often with a lemma the lexicon gives ("come" with "comer" more than with "comar"), or that lemma is a guess they
  never met; a word they never met keeps a lemma its rule of form found among theirs, unless the lexicon gives one they
  met more often ("comen" is "comer", met in a dozen forms, not "comir", a lemma a treebank was once tagged with), and
  takes the lexicon's in place of one guessed from another verb. Measured on the same test files, the lemma moves by
  0.05 points at most, and the reasoning in seven languages (`bench/reasoning.json`) rises.
- In a conversation, a word the lexicon gives more than one lemma is read with the one told before ("come" is the
  "comer" of "comen"), a name told before is a name, whatever the tagger guessed ("Rex"), and a sentence with no verb
  read takes as its verb the one word only the lexicon gives as one, if the treebanks never saw that word as something
  else ("blaffen" of "alle honden blaffen", "late" of "nenhum gato late"). A word they never met, read as none of the lexicon's parts of speech, takes the
  lexicon's reading nearest to the tagger's.
- Measured on the test files of the treebanks and PUD: the lemma rises on every file of the seven languages (Italian
  +0.4 to +0.8 points, the words never seen +2.8 to +4.5; German +0.2 to +0.6, the words never seen +1.2 to +3.3).

As derived from Wiktionary, the lexicons are shared under CC BY-SA 4.0, with credit to the authors of Wiktionary.

## Small words (language of a message)

The `<language>.small` files are the small words each language writes, made by `tools/Learn-LambekSmallWords.ps1`
from the forms models above, nothing written by hand: a word its treebanks wrote as a determiner, a preposition, a
pronoun, a conjunction, an auxiliary or a particle more than half the times they wrote it, at least 2 in 10 000 of all
the words they wrote, and that no other language writes as a small word ten times as often (an English "the" quoted in a
German newspaper is no German word). They tell the language of a message where the lists written by hand forget one
("y" of Spanish), for the readers of general rules and the language of a chat (`Get-LambekLanguageScore -Forms`); the
router, the guards and the readers of requests keep the words written by hand, which they were measured with.

## The words of the emoji (`<language>.emoji`)

The `<language>.emoji` files give each emoji its name and its keywords in the language, from the annotations of Unicode
CLDR as emojibase-data 18.0.0 (MIT) publishes them, Emoji 15 and before (the fonts of the systems do not all draw
the newer ones yet), made by `tools/Learn-LambekEmoji.ps1` (the hash of each file read is
at the top of the file made); skin tones are left out, an emoji being read the same in every tone. Nothing is written by
hand for an emoji or a language: a reaction to an answer is read as these words, with what Lambek already knows of
words (`Get-LambekReaction`): a word of thanks of the language ("merci" for the folded hands), a word of agreement or
its word for yes ("d'accord", "super", "yes" for the thumb up), a word that denies ("non" for the thumb down); an emoji
with none of them is said not understood. A reaction is never an order and nothing is learned from it.

The CLDR annotations are shared under the Unicode License v3; emojibase-data under the MIT license.

## The nouns of an act (`<language>.deverbal.gz`)

The `<language>.deverbal.gz` files give the nouns that say the act of a verb, with that verb ("eliminacion",
"eliminar"; "Umbenennung", "umbenennen"), made by `tools/Learn-LambekDeverbal.ps1` from the derivations of UniMorph
(CC BY-SA 3.0, made from Wiktionary): every noun UniMorph says is made from a verb. Princeton WordNet 3.0 (WordNet
License) links the nouns of acts and events to their verb, and the Open Multilingual Wordnet 1.4 gives the words of
those meanings in French, Spanish, Portuguese, Italian and Dutch: a noun and a verb of two linked meanings that start
the same way are kept too ("suppression", "supprimer"; "eliminazione", "eliminare"; "verwijdering", "verwijderen").
Neither says every one, so the ways the language makes a noun of a verb are learned from those they say (what the
verb loses at its end, what the noun gains: "create", "creation") and those met with at least a hundredth of them are
applied to the verbs of the dictionary of the language, a noun being kept when the dictionary knows it as a noun. The
hash of the derivations read and the ways learned are at the top of each file. Lambek reads them only to propose a
request said with the noun of its action ("the deletion of read-only files": "delete read-only files?"), never to act
on it. UniMorph has no derivations for Italian and Dutch: theirs come from WordNet alone.

| Language | UniMorph | Commit |
| --- | --- | --- |
| `fr` | [unimorph/fra](https://github.com/unimorph/fra) `fra.derivations` | f672f8cceb2d5f5a1e2241b5622c8845f8274635 |
| `en` | [unimorph/eng](https://github.com/unimorph/eng) `eng.derivations.tsv` | 66e0e9e8e2dcd196da081a25a48e5c1fe3d8b49b |
| `de` | [unimorph/deu](https://github.com/unimorph/deu) `deu.derivations` | d226d2112d3490d8f04ece10d4538123d4297a39 |
| `es` | [unimorph/spa](https://github.com/unimorph/spa) `spa.derivations` | b9655efb0e5ce0f99809badaa7f4e93017ab8430 |
| `pt` | [unimorph/por](https://github.com/unimorph/por) `por.derivations` | fc2778e08e2da476d9d2f27f15f218b1cbb25ad5 |

| Language | Wordnet, from [omw-data](https://github.com/omwn/omw-data) 1.4 | License |
| --- | --- | --- |
| `fr` | WOLF | CeCILL-C |
| `es` | Multilingual Central Repository | CC BY 3.0 |
| `pt` | OpenWN-PT | CC BY-SA |
| `it` | MultiWordNet | CC BY 3.0 |
| `nl` | Open Dutch WordNet | CC BY-SA 4.0 |

## The things an order acts on (`<language>.things.gz`)

The `<language>.things.gz` files say which nouns name things kept as files or folders and which name other things, made
by `tools/Learn-LambekThings.ps1` from the examples of [tldr-pages](https://github.com/tldr-pages/tldr) (CC BY 4.0,
tldr-pages contributors), the pages of every platform at commit fa448cac6e8e2701dcf1ded9c540a15a0b3ba144. Each example
says what a command does, then gives the command: whether the command takes a path tells what the noun is ("Remove a
file", `rm {{path/to/file}}`; "Remove a container", `docker rm {{container}}`). Each line gives the noun, how many pages
say it, the share of them (in thousandths, each page once) where it had a path, and the actions of Lambek whose own
command says it. The examples of the test split of `bench/phrasings.json` are never read. Lambek reads them only to
choose what to ask, never to act.
