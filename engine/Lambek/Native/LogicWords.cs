using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

// A word of logic of a language, as written: one that says of how many things a sentence is ("all": every one,
// "some": at least one, "no": none), learned, never written by hand
public sealed class LambekLogicWord
{
    public string Kind;
    public string Word;
    // The sentences where the word was met with that kind on the other side, and all those where it was met
    public int Together;
    public int Seen;
}

// The words of logic of a language, learned from sentences translated from and to English. The English side says the
// kind: the treebank of English tags "all", "every", "each" PronType=Tot, "some" PronType=Ind, "no" PronType=Neg, and
// its model reads them so in context. A word of the other language is of that kind when its treebank saw it as a
// determiner or a pronoun, and it is met in at least `least` pairs with that kind on the English side, and with it in
// most of the pairs it is met in. Under a negation the English side says none for some: "I do not see anyone" is "no one".
// Counts only, in integers, every sentence in the order given: the same sentences give the same words on every machine
public static class LambekLogicWords
{
    public const string Format = "lambek-logic-1";

    public static string KindOf(string upos, string feats)
    {
        if (upos != "DET" && upos != "PRON") return null;
        foreach (string feature in (feats ?? "").Split('|'))
        {
            if (feature == "PronType=Tot") return "all";
            if (feature == "PronType=Ind") return "some";
            if (feature == "PronType=Neg") return "no";
        }
        return null;
    }

    public static List<LambekLogicWord> Learn(LambekForms english, LambekForms other, IList<string> englishSide, IList<string> otherSide, int least, int longest)
    {
        return Learn(other, Read(english, other, englishSide, otherSide, longest), least);
    }

    // The pairs as the models of their languages read them, both sides at most `longest` words: read once, for the words
    // of logic and for those that say not
    public static List<LambekFormReading[][]> Read(LambekForms english, LambekForms other, IList<string> englishSide, IList<string> otherSide, int longest)
    {
        List<LambekFormReading[][]> pairs = new List<LambekFormReading[][]>();
        int count = Math.Min(englishSide.Count, otherSide.Count);
        for (int i = 0; i < count; i++)
        {
            LambekFormReading[] first = english.ReadText(englishSide[i] ?? "");
            if (first.Length == 0 || first.Length > longest) continue;
            LambekFormReading[] second = other.ReadText(otherSide[i] ?? "");
            if (second.Length == 0 || second.Length > longest) continue;
            pairs.Add(new[] { first, second });
        }
        return pairs;
    }

    public static List<LambekLogicWord> Learn(LambekForms other, IList<LambekFormReading[][]> pairs, int least)
    {
        Dictionary<string, int> kinds = new Dictionary<string, int>(StringComparer.Ordinal);
        Dictionary<string, int> seen = new Dictionary<string, int>(StringComparer.Ordinal);
        Dictionary<string, int> together = new Dictionary<string, int>(StringComparer.Ordinal);
        foreach (LambekFormReading[][] pair in pairs)
        {
            LambekFormReading[] first = pair[0];
            LambekFormReading[] second = pair[1];
            HashSet<string> found = new HashSet<string>(StringComparer.Ordinal);
            bool denied = first.Any(word => ("|" + (word.Feats ?? "") + "|").Contains("|Polarity=Neg|"));
            foreach (LambekFormReading word in first)
            {
                string kind = KindOf(word.Upos, word.Feats);
                // (and the pronoun that asks who: English, the side every pair is read by, tags it PronType=Int, as it
                // tags "what", and says it "who"; the word of the other side met with it asks who too)
                if (kind == null && word.Upos == "PRON" && ("|" + (word.Feats ?? "") + "|").Contains("|PronType=Int|") && string.Equals(word.Lemma, "who", StringComparison.OrdinalIgnoreCase)) kind = "who";
                // Not at least one is none: "I don't have anything" says what "non ho niente" says, and "not a",
                // what "kein" says ("a bee is not a bird": "eine Biene ist kein Vogel")
                if (denied && (kind == "some" || (word.Upos == "DET" && ("|" + (word.Feats ?? "") + "|").Contains("|Definite=Ind|")))) kind = "no";
                if (kind != null) found.Add(kind);
            }
            // (a word once a sentence, as written; one the treebank saw as a determiner or a pronoun, and anything else)
            HashSet<string> lemmas = new HashSet<string>(StringComparer.Ordinal);
            HashSet<string> determiners = new HashSet<string>(StringComparer.Ordinal);
            foreach (LambekFormReading word in second)
            {
                string form = (word.Form ?? "").ToLowerInvariant();
                if (form.Length == 0 || !form.Any(char.IsLetter)) continue;
                lemmas.Add(form);
                string[] tags;
                if (other.Tags.TryGetValue(form, out tags) && tags.Any(tag => tag.StartsWith("DET|", StringComparison.Ordinal) || tag.StartsWith("PRON|", StringComparison.Ordinal))) determiners.Add(form);
            }
            foreach (string kind in found) { int n; kinds.TryGetValue(kind, out n); kinds[kind] = n + 1; }
            foreach (string lemma in lemmas)
            {
                int n; seen.TryGetValue(lemma, out n); seen[lemma] = n + 1;
                if (!determiners.Contains(lemma)) continue;
                foreach (string kind in found)
                {
                    string key = kind + "\t" + lemma;
                    together.TryGetValue(key, out n); together[key] = n + 1;
                }
            }
        }
        List<LambekLogicWord> words = new List<LambekLogicWord>();
        foreach (KeyValuePair<string, int> pair in together.OrderBy(p => p.Key, StringComparer.Ordinal))
        {
            string[] parts = pair.Key.Split('\t');
            int met = seen[parts[1]];
            // Met often enough with that kind, and with it in most of the pairs it is met in
            if (pair.Value < least || 2 * pair.Value <= met) continue;
            words.Add(new LambekLogicWord { Kind = parts[0], Word = parts[1], Together = pair.Value, Seen = met });
        }
        return words;
    }

    // The words of logic of the language of a treebank itself, as its annotators tagged them
    public static List<LambekLogicWord> FromTags(LambekForms model)
    {
        Dictionary<string, LambekLogicWord> words = new Dictionary<string, LambekLogicWord>(StringComparer.Ordinal);
        foreach (KeyValuePair<string, string[]> pair in model.Tags)
        {
            foreach (string tag in pair.Value)
            {
                int bar = tag.IndexOf('|');
                if (bar < 0) continue;
                string kind = KindOf(tag.Substring(0, bar), tag.Substring(bar + 1));
                if (kind == null) continue;
                string lemma = pair.Key.ToLowerInvariant();
                string key = kind + "\t" + lemma;
                if (!words.ContainsKey(key)) words[key] = new LambekLogicWord { Kind = kind, Word = lemma, Together = 0, Seen = 0 };
            }
        }
        return words.OrderBy(p => p.Key, StringComparer.Ordinal).Select(p => p.Value).ToList();
    }

    // The words that say not of a language, learned from sentences translated from and to English: the English side says
    // whether a sentence is denied (a word its model reads Polarity=Neg or PronType=Neg: "not", "n't", "never", "no",
    // "nothing"). A word of the other language says not when its model reads it as a word of grammar (an adverb, a
    // particle, a pronoun or a determiner) in at least nine of ten of the pairs it is met in, and it is met in at least
    // `least` pairs with a denied English side, in two thirds of those where it is met (Denials below)
    public static List<LambekLogicWord> Denials(IList<LambekFormReading[][]> pairs, int least)
    {
        List<bool> denied = new List<bool>();
        List<string[]> words = new List<string[]>();
        List<string[]> grammar = new List<string[]>();
        foreach (LambekFormReading[][] pair in pairs)
        {
            LambekFormReading[] first = pair[0];
            LambekFormReading[] second = pair[1];
            denied.Add(first.Any(word => ("|" + (word.Feats ?? "") + "|").Contains("|Polarity=Neg|") || ("|" + (word.Feats ?? "") + "|").Contains("|PronType=Neg|")));
            HashSet<string> all = new HashSet<string>(StringComparer.Ordinal);
            HashSet<string> small = new HashSet<string>(StringComparer.Ordinal);
            foreach (LambekFormReading word in second)
            {
                string form = (word.Form ?? "").ToLowerInvariant();
                if (form.Length == 0 || !form.Any(char.IsLetter)) continue;
                all.Add(form);
                if (word.Upos == "ADV" || word.Upos == "PART" || word.Upos == "PRON" || word.Upos == "DET") small.Add(form);
            }
            words.Add(all.ToArray());
            grammar.Add(small.ToArray());
        }
        List<LambekLogicWord> found = Denials(denied, words, grammar, least, true);
        // (and a word that goes with an English word saying not by itself, not "not" said beside a verb: "jamais", the
        // "never" of "ne ... jamais", is met mostly beside "ne", and still says not alone, "jamais de la vie")
        Dictionary<string, int> seen = new Dictionary<string, int>(StringComparer.Ordinal);
        Dictionary<string, int> small2 = new Dictionary<string, int>(StringComparer.Ordinal);
        Dictionary<string, int> with = new Dictionary<string, int>(StringComparer.Ordinal);
        for (int i = 0; i < pairs.Count; i++)
        {
            HashSet<string> saying = new HashSet<string>(StringComparer.Ordinal);
            foreach (LambekFormReading word in pairs[i][0])
            {
                string feats = "|" + (word.Feats ?? "") + "|";
                string lemma = (word.Lemma ?? "").ToLowerInvariant();
                if ((feats.Contains("|Polarity=Neg|") || feats.Contains("|PronType=Neg|")) && lemma != "not") saying.Add(lemma);
            }
            foreach (string w in words[i])
            {
                int n; seen.TryGetValue(w, out n); seen[w] = n + 1;
                foreach (string e in saying) { string key = e + "\t" + w; with.TryGetValue(key, out n); with[key] = n + 1; }
            }
            foreach (string w in grammar[i]) { int n; small2.TryGetValue(w, out n); small2[w] = n + 1; }
        }
        HashSet<string> have = new HashSet<string>(found.Select(w => w.Word), StringComparer.Ordinal);
        foreach (KeyValuePair<string, int> pair in with.OrderByDescending(p => p.Value).ThenBy(p => p.Key, StringComparer.Ordinal))
        {
            string word = pair.Key.Split('\t')[1];
            int met = seen[word];
            int grammatical; small2.TryGetValue(word, out grammatical);
            if (have.Contains(word) || pair.Value < least || 3L * pair.Value < 2L * met || 10L * grammatical < 9L * met) continue;
            have.Add(word);
            found.Add(new LambekLogicWord { Kind = "not", Word = word, Together = pair.Value, Seen = met });
        }
        return found.OrderBy(w => w.Word, StringComparer.Ordinal).ToList();
    }

    // The words that say not, from sentences said denied or not and their words (and, when known, those of them read as
    // words of grammar, in nine of ten of the sentences they are met in). Taken from the most met with a denial down: a
    // word met with one mostly beside a word already taken does not say not itself ("gar" of "gar nicht", "besonders"
    // of "nicht besonders"), so each is counted only in the sentences where none taken before is. Not so when what is
    // said denied is a word itself, not a sentence: "don" and "t" of "don't" both say not
    public static List<LambekLogicWord> Denials(IList<bool> denied, IList<string[]> words, IList<string[]> grammar, int least, bool aside)
    {
        return Taken("not", denied, words, grammar, least, aside, 9, 10);
    }

    // The words of a language that say what a few English words say ("maybe", "perhaps": a doubt; "except", "without":
    // what is left out), from the same pairs: for each of those English words, the word of the other language most tied
    // to it (the most Dice, twice the pairs they are met in together over the pairs each is met in), met with it in at
    // least `least` pairs. A word of the other language is one read as a word of grammar (adverb, adposition,
    // conjunction, particle, pronoun, determiner) in most of the pairs it is met in, or two words one after the other
    // ("tal vez", "a part"). So "sauf", met with "except" in only a third of its pairs (also "all but"), is still the
    // word that says it
    public static List<LambekLogicWord> Anchored(IList<LambekFormReading[][]> pairs, string kind, ICollection<string> anchors, int least)
    {
        List<string> said = anchors.Select(a => a.ToLowerInvariant()).Distinct(StringComparer.Ordinal).ToList();
        Dictionary<string, int> seen = new Dictionary<string, int>(StringComparer.Ordinal);
        Dictionary<string, int> small = new Dictionary<string, int>(StringComparer.Ordinal);
        Dictionary<string, int> anchored = new Dictionary<string, int>(StringComparer.Ordinal);
        Dictionary<string, int> together = new Dictionary<string, int>(StringComparer.Ordinal);
        foreach (LambekFormReading[][] pair in pairs)
        {
            HashSet<string> marks = new HashSet<string>(StringComparer.Ordinal);
            foreach (LambekFormReading word in pair[0])
            {
                foreach (string anchor in said)
                {
                    if (string.Equals((word.Form ?? "").ToLowerInvariant(), anchor, StringComparison.Ordinal) || string.Equals((word.Lemma ?? "").ToLowerInvariant(), anchor, StringComparison.Ordinal)) marks.Add(anchor);
                }
            }
            foreach (string anchor in marks) { int n; anchored.TryGetValue(anchor, out n); anchored[anchor] = n + 1; }
            HashSet<string> all = new HashSet<string>(StringComparer.Ordinal);
            HashSet<string> grammatical = new HashSet<string>(StringComparer.Ordinal);
            string before = null, earlier = null;
            foreach (LambekFormReading word in pair[1])
            {
                string form = (word.Form ?? "").ToLowerInvariant();
                if (form.Length == 0 || !form.Any(char.IsLetter)) { before = null; earlier = null; continue; }
                all.Add(form);
                if (before != null) all.Add(before + " " + form);
                if (earlier != null) all.Add(earlier + " " + before + " " + form);
                earlier = before;
                before = form;
                if (word.Upos == "ADV" || word.Upos == "ADP" || word.Upos == "SCONJ" || word.Upos == "CCONJ" || word.Upos == "PART" || word.Upos == "PRON" || word.Upos == "DET") grammatical.Add(form);
            }
            foreach (string form in all)
            {
                int n; seen.TryGetValue(form, out n); seen[form] = n + 1;
                foreach (string anchor in marks) { string key = anchor + "\t" + form; together.TryGetValue(key, out n); together[key] = n + 1; }
            }
            foreach (string form in grammatical) { int n; small.TryGetValue(form, out n); small[form] = n + 1; }
        }
        Dictionary<string, LambekLogicWord> found = new Dictionary<string, LambekLogicWord>(StringComparer.Ordinal);
        foreach (string anchor in said)
        {
            int count;
            if (!anchored.TryGetValue(anchor, out count)) continue;
            Dictionary<string, double> ties = new Dictionary<string, double>(StringComparer.Ordinal);
            Dictionary<string, int> with = new Dictionary<string, int>(StringComparer.Ordinal);
            foreach (KeyValuePair<string, int> pair in together)
            {
                string[] parts = pair.Key.Split('\t');
                // (and met with it in at least a tenth of the pairs it is met in: "de", the most tied to "apart" of
                // "apart from", is met in fifty thousand)
                if (parts[0] != anchor || pair.Value < least || 10L * pair.Value < seen[parts[1]]) continue;
                string form = parts[1];
                int grammatical; small.TryGetValue(form, out grammatical);
                if (!form.Contains(' ') && 2L * grammatical < seen[form]) continue;
                ties[form] = 2.0 * pair.Value / (count + seen[form]);
                with[form] = pair.Value;
            }
            if (ties.Count == 0) continue;
            // (every word at least half as tied to it as the most tied: "maybe" is "tal vez" and "quizas"; a word that
            // only holds one taken already, or is held in one, is the same word: "peut-etre que" is "peut-etre")
            double most = ties.Values.Max();
            foreach (KeyValuePair<string, double> tie in ties.OrderByDescending(t => t.Value).ThenBy(t => t.Key, StringComparer.Ordinal))
            {
                if (2 * tie.Value < most || found.ContainsKey(tie.Key)) continue;
                string[] mine = tie.Key.Split(' ');
                if (found.Keys.Any(other => { string[] theirs = other.Split(' '); return Holds(mine, theirs) || Holds(theirs, mine); })) continue;
                found[tie.Key] = new LambekLogicWord { Kind = kind, Word = tie.Key, Together = with[tie.Key], Seen = seen[tie.Key] };
            }
        }
        return found.Values.OrderBy(w => w.Word, StringComparer.Ordinal).ToList();
    }

    // Whether the words of one hold those of another one after the other ("a lo mejor" holds "lo mejor")
    static bool Holds(string[] longer, string[] shorter)
    {
        for (int i = 0; i + shorter.Length <= longer.Length; i++)
        {
            bool all = true;
            for (int j = 0; j < shorter.Length && all; j++) all = longer[i + j] == shorter[j];
            if (all) return true;
        }
        return false;
    }

    // The words of a kind, from sentences marked or not and their words (and those of them read as words of grammar; two
    // words one after the other are read as one, none of grammar), taken from the most met with a mark down
    static List<LambekLogicWord> Taken(string kind, IList<bool> denied, IList<string[]> words, IList<string[]> grammar, int least, bool aside, int share, int of)
    {
        Dictionary<string, int> seen = new Dictionary<string, int>(StringComparer.Ordinal);
        Dictionary<string, int> small = new Dictionary<string, int>(StringComparer.Ordinal);
        Dictionary<string, int> together = new Dictionary<string, int>(StringComparer.Ordinal);
        for (int i = 0; i < words.Count; i++)
        {
            foreach (string word in words[i])
            {
                int n; seen.TryGetValue(word, out n); seen[word] = n + 1;
                if (denied[i]) { together.TryGetValue(word, out n); together[word] = n + 1; }
            }
            if (grammar == null || grammar[i] == null) continue;
            foreach (string word in grammar[i]) { int n; small.TryGetValue(word, out n); small[word] = n + 1; }
        }
        List<string> candidates = together
            .Where(p => p.Value >= least && (grammar == null || p.Key.Contains(' ') || (small.ContainsKey(p.Key) && (long) of * small[p.Key] >= (long) share * seen[p.Key])))
            .OrderByDescending(p => p.Value).ThenBy(p => p.Key, StringComparer.Ordinal).Select(p => p.Key).ToList();
        List<LambekLogicWord> found = new List<LambekLogicWord>();
        HashSet<string> taken = new HashSet<string>(StringComparer.Ordinal);
        foreach (string candidate in candidates)
        {
            int alone = 0, aloneDenied = 0;
            for (int i = 0; i < words.Count; i++)
            {
                if (!words[i].Contains(candidate) || (aside && words[i].Any(taken.Contains))) continue;
                alone++;
                if (denied[i]) aloneDenied++;
            }
            if (aloneDenied < least || 3L * aloneDenied < 2L * alone) continue;
            taken.Add(candidate);
            found.Add(new LambekLogicWord { Kind = kind, Word = candidate, Together = aloneDenied, Seen = alone });
        }
        return found.OrderBy(w => w.Word, StringComparer.Ordinal).ToList();
    }

    // The words that ask which one of a language: those its treebanks tag as a determiner that asks (PronType=Int):
    // "quel", "which", "welche"
    public static List<LambekLogicWord> Askers(LambekForms model)
    {
        SortedSet<string> found = new SortedSet<string>(StringComparer.Ordinal);
        foreach (KeyValuePair<string, string[]> pair in model.Tags)
        {
            foreach (string tag in pair.Value)
            {
                if (!tag.StartsWith("DET|", StringComparison.Ordinal)) continue;
                foreach (string feature in tag.Substring(4).Split('|'))
                {
                    if (feature.StartsWith("PronType=", StringComparison.Ordinal) && feature.Substring(9).Split(',').Contains("Int")) found.Add(pair.Key.ToLowerInvariant());
                }
            }
        }
        // (not one written without its accents as a word that does not ask: "que", the "qu\u00e9" written plain, is mostly said
        // "that", "quiero que vengas")
        Func<string, string> plain = word => new string(word.Normalize(System.Text.NormalizationForm.FormD)
            .Where(c => System.Globalization.CharUnicodeInfo.GetUnicodeCategory(c) != System.Globalization.UnicodeCategory.NonSpacingMark).ToArray())
            .Normalize(System.Text.NormalizationForm.FormC);
        return found.Where(word =>
        {
            string written = plain(word);
            string[] tags;
            return written == word || found.Contains(written) || !model.Tags.TryGetValue(written, out tags);
        }).Select(word => new LambekLogicWord { Kind = "which", Word = word, Together = 0, Seen = 0 }).ToList();
    }

    // The copulas of a language, the verbs that only join what is said to the one it is said of ("est" of "Tom est un
    // chat"): the lemmas its treebanks tag with the relation cop, those of at least a tenth of them all
    public static List<LambekLogicWord> Copulas(IEnumerable<string> paths)
    {
        Dictionary<string, int> counts = new Dictionary<string, int>(StringComparer.Ordinal);
        int total = 0;
        foreach (string path in paths)
        {
            foreach (string line in File.ReadLines(path))
            {
                if (line.Length == 0 || line[0] == '#') continue;
                string[] fields = line.Split('\t');
                if (fields.Length < 8 || fields[7] != "cop") continue;
                string lemma = fields[2].ToLowerInvariant();
                int n; counts.TryGetValue(lemma, out n); counts[lemma] = n + 1;
                total++;
            }
        }
        return counts.Where(p => 10 * p.Value >= total).OrderBy(p => p.Key, StringComparer.Ordinal)
            .Select(p => new LambekLogicWord { Kind = "copula", Word = p.Key, Together = p.Value, Seen = total }).ToList();
    }

    // The article a negation puts before what is done to ("n'a pas de poils"): among the indefinite articles of objects
    // (DET, Definite=Ind, its word the obj of the clause), the one at least 4 times more often after a word tagged
    // Polarity=Neg than in sentences with none, seen there at least `least` times; and the first letters before which
    // it is written cut ("d'oiseaux"), those more often after its cut form than after it. Nothing for a language whose
    // negation keeps its articles ("does not have a tail")
    public static List<LambekLogicWord> Negated(IEnumerable<string> paths, int least)
    {
        Dictionary<string, int> denied = new Dictionary<string, int>(StringComparer.Ordinal);
        Dictionary<string, int> plain = new Dictionary<string, int>(StringComparer.Ordinal);
        int deniedTotal = 0, plainTotal = 0;
        List<string[][]> sentences = new List<string[][]>();
        foreach (string path in paths)
        {
            List<string[]> words = new List<string[]>();
            foreach (string line in File.ReadLines(path).Concat(new[] { "" }))
            {
                if (line.Length == 0)
                {
                    if (words.Count > 0) sentences.Add(words.ToArray());
                    words = new List<string[]>();
                    continue;
                }
                if (line[0] == '#') continue;
                string[] fields = line.Split('\t');
                if (fields.Length < 10 || fields[0].Contains("-") || fields[0].Contains(".")) continue;
                words.Add(fields);
            }
        }
        // (a cut form is said as the word it is cut from: "d'" is "de")
        Func<string[], string> full = w => w[1].EndsWith("'", StringComparison.Ordinal) || w[1].EndsWith("’", StringComparison.Ordinal) ? w[2].ToLowerInvariant() : w[1].ToLowerInvariant();
        foreach (string[][] sentence in sentences)
        {
            Dictionary<string, string> relation = sentence.ToDictionary(w => w[0], w => w[7], StringComparer.Ordinal);
            int negation = Array.FindIndex(sentence, w => ("|" + w[5] + "|").Contains("|Polarity=Neg|"));
            for (int i = 0; i < sentence.Length; i++)
            {
                string[] w = sentence[i];
                string head;
                if (w[3] != "DET" || !("|" + w[5] + "|").Contains("|Definite=Ind|") || !relation.TryGetValue(w[6], out head) || head != "obj") continue;
                if (negation < 0) { int n; plain.TryGetValue(full(w), out n); plain[full(w)] = n + 1; plainTotal++; }
                else if (i > negation) { int n; denied.TryGetValue(full(w), out n); denied[full(w)] = n + 1; deniedTotal++; }
            }
        }
        List<LambekLogicWord> found = new List<LambekLogicWord>();
        if (deniedTotal == 0 || plainTotal == 0) return found;
        KeyValuePair<string, int> best = denied.Where(p => p.Value >= least)
            .Where(p => { int n; plain.TryGetValue(p.Key, out n); return (long) p.Value * plainTotal >= 4L * n * deniedTotal; })
            .OrderByDescending(p => p.Value).ThenBy(p => p.Key, StringComparer.Ordinal).FirstOrDefault();
        if (best.Key == null) return found;
        found.Add(new LambekLogicWord { Kind = "negated", Word = best.Key, Together = best.Value, Seen = deniedTotal });
        Dictionary<string, int> cut = new Dictionary<string, int>(StringComparer.Ordinal);
        Dictionary<string, int> whole = new Dictionary<string, int>(StringComparer.Ordinal);
        Dictionary<string, string> cutForm = new Dictionary<string, string>(StringComparer.Ordinal);
        foreach (string[][] sentence in sentences)
        {
            for (int i = 0; i + 1 < sentence.Length; i++)
            {
                string form = sentence[i][1].ToLowerInvariant();
                string next = sentence[i + 1][1].ToLowerInvariant();
                if (next.Length == 0 || !char.IsLetter(next[0])) continue;
                string first = next.Substring(0, 1);
                bool isCut = (form.EndsWith("'", StringComparison.Ordinal) || form.EndsWith("’", StringComparison.Ordinal)) && sentence[i][2].ToLowerInvariant() == best.Key;
                if (isCut) { int n; cut.TryGetValue(first, out n); cut[first] = n + 1; cutForm[first] = form.Substring(0, form.Length - 1) + "'"; }
                else if (form == best.Key) { int n; whole.TryGetValue(first, out n); whole[first] = n + 1; }
            }
        }
        foreach (KeyValuePair<string, int> pair in cut.OrderBy(p => p.Key, StringComparer.Ordinal))
        {
            int n; whole.TryGetValue(pair.Key, out n);
            if (pair.Value >= 2 && pair.Value > n) found.Add(new LambekLogicWord { Kind = "elided", Word = cutForm[pair.Key] + " " + pair.Key, Together = pair.Value, Seen = pair.Value + n });
        }
        return found;
    }

    public static void Write(string path, string source, IEnumerable<LambekLogicWord> words)
    {
        using (StreamWriter writer = new StreamWriter(path, false, new System.Text.UTF8Encoding(false)))
        {
            writer.NewLine = "\n";
            writer.WriteLine("# " + Format + "\t" + source);
            foreach (LambekLogicWord word in words) writer.WriteLine(word.Kind + "\t" + word.Word + "\t" + word.Together + "\t" + word.Seen);
        }
    }

    public static List<LambekLogicWord> Read(string path)
    {
        List<LambekLogicWord> words = new List<LambekLogicWord>();
        foreach (string line in File.ReadAllLines(path))
        {
            if (line.Length == 0 || line.StartsWith("#", StringComparison.Ordinal)) continue;
            string[] parts = line.Split('\t');
            if (parts.Length < 4) continue;
            words.Add(new LambekLogicWord { Kind = parts[0], Word = parts[1], Together = int.Parse(parts[2]), Seen = int.Parse(parts[3]) });
        }
        return words;
    }
}
