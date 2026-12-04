using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

// The small words a language talks with, learned, never written: from the tags of its forms model (the articles are
// the words most often tagged DET with PronType=Art; the speaker, the pronouns tagged Person=1...), from its treebanks
// (the word that says whose: the preposition most often the case of a noun that depends on a noun) and from sentences
// translated from English (Tatoeba: "Yes." is "Ja.", "I don't know." is "Ich weiss nicht.")
public static class LambekDialogueWords
{
    // A class of words: a part of speech and the features its words must have, read on the tag each word is most
    // often seen with ("ein": DET|...|Definite=Ind|...|PronType=Art)
    static readonly Dictionary<string, Tuple<string, string[]>> Classes = new Dictionary<string, Tuple<string, string[]>>(StringComparer.Ordinal)
    {
        { "Articles", Tuple.Create("DET", new[] { "PronType=Art" }) },
        { "Indefinite", Tuple.Create("DET", new[] { "PronType=Art", "Definite=Ind" }) },
        { "Definite", Tuple.Create("DET", new[] { "PronType=Art", "Definite=Def" }) },
        { "Demonstratives", Tuple.Create("DET", new[] { "PronType=Dem" }) },
        { "Owners", Tuple.Create("DET", new[] { "Poss=Yes" }) },
        { "Determiners", Tuple.Create("DET", new string[0]) },
        { "Speaker", Tuple.Create("PRON", new[] { "Person=1", "Number=Sing", "!Poss=Yes" }) },
        { "Speakers", Tuple.Create("PRON", new[] { "Person=1", "!Poss=Yes" }) },
        { "Addressee", Tuple.Create("PRON", new[] { "Person=2", "!Poss=Yes" }) },
        { "Pronouns", Tuple.Create("PRON", new[] { "Person=3", "PronType=Prs" }) },
        { "Interrogatives", Tuple.Create("PRON", new[] { "PronType=Int" }) },
        { "Prepositions", Tuple.Create("ADP", new string[0]) },
        { "Conjunctions", Tuple.Create("CCONJ", new string[0]) },
        { "Auxiliaries", Tuple.Create("AUX", new string[0]) },
        { "Negations", Tuple.Create("", new[] { "Polarity=Neg" }) },
    };

    // (how often each word is said in sentences of the language: the small words of a language are said often; a
    // word of another language quoted in its treebanks, "the" in German, is not)
    public static SortedDictionary<string, string[]> Lists(LambekForms model, string[] said, int least)
    {
        Dictionary<string, int> seenTimes = new Dictionary<string, int>(StringComparer.Ordinal);
        System.Text.RegularExpressions.Regex wordPattern = new System.Text.RegularExpressions.Regex(@"\p{L}+['\u2019]|\p{L}+(?:-\p{L}+)*");
        foreach (string sentence in said)
        {
            foreach (System.Text.RegularExpressions.Match match in wordPattern.Matches(sentence.ToLowerInvariant()))
            {
                int n; seenTimes.TryGetValue(match.Value, out n); seenTimes[match.Value] = n + 1;
            }
        }
        SortedDictionary<string, string[]> lists = new SortedDictionary<string, string[]>(StringComparer.Ordinal);
        // (a language whose treebanks tag the words that say whose as pronouns, Dutch "mijn": those, as its owners)
        Dictionary<string, Tuple<string, string[]>> classes = new Dictionary<string, Tuple<string, string[]>>(Classes, StringComparer.Ordinal);
        classes["OwnerPronouns"] = Tuple.Create("PRON", new[] { "Poss=Yes" });
        foreach (KeyValuePair<string, Tuple<string, string[]>> pair in classes)
        {
            SortedSet<string> words = new SortedSet<string>(StringComparer.Ordinal);
            foreach (KeyValuePair<string, string[]> word in model.Tags)
            {
                // (written in lower case, a word of the language and not a name; seen often enough to be sure of it)
                if (word.Value.Length == 0 || word.Key != word.Key.ToLowerInvariant() || !word.Key.Any(char.IsLetter)) continue;
                int seen;
                if (!seenTimes.TryGetValue(word.Key, out seen) || seen < least) continue;
                string first = word.Value[0];
                int bar = first.IndexOf('|');
                string upos = bar < 0 ? first : first.Substring(0, bar);
                string feats = "|" + (bar < 0 ? "" : first.Substring(bar + 1)) + "|";
                if (pair.Value.Item1.Length > 0 && upos != pair.Value.Item1) continue;
                // (a feature of several values holds each: "PronType=Int,Rel" is Int)
                if (pair.Value.Item2.All(feature => Has(feats, feature))) words.Add(word.Key);
            }
            lists[pair.Key] = words.ToArray();
        }
        if (lists["Owners"].Length == 0) lists["Owners"] = lists["OwnerPronouns"];
        lists.Remove("OwnerPronouns");
        return lists;
    }

    static bool Has(string feats, string feature)
    {
        // (a feature it must not have: "!Poss=Yes", "mijn" is not who speaks)
        if (feature.StartsWith("!", StringComparison.Ordinal)) return !Has(feats, feature.Substring(1));
        int equals = feature.IndexOf('=');
        string name = feature.Substring(0, equals + 1);
        string value = feature.Substring(equals + 1);
        foreach (string part in feats.Split('|'))
        {
            if (part.StartsWith(name, StringComparison.Ordinal) && part.Substring(name.Length).Split(',').Contains(value)) return true;
        }
        return false;
    }

    // The word that says whose ("le chat de ma soeur", "the cat of my sister", "die Katze von"): the preposition most
    // often the case of a noun that depends on a noun (nmod), and its written forms
    public static string[] Of(IEnumerable<string> paths)
    {
        Dictionary<string, int> counts = new Dictionary<string, int>(StringComparer.Ordinal);
        foreach (string path in paths)
        {
            List<string[]> words = new List<string[]>();
            foreach (string line in File.ReadLines(path).Concat(new[] { "" }))
            {
                if (line.Length == 0)
                {
                    Dictionary<string, string[]> byId = words.ToDictionary(w => w[0], w => w, StringComparer.Ordinal);
                    foreach (string[] w in words)
                    {
                        string[] head;
                        if (w[3] != "ADP" || w[7] != "case" || !byId.TryGetValue(w[6], out head) || head[7] != "nmod") continue;
                        string lemma = w[2].ToLowerInvariant();
                        int n; counts.TryGetValue(lemma, out n); counts[lemma] = n + 1;
                    }
                    words = new List<string[]>();
                    continue;
                }
                if (line[0] == '#') continue;
                string[] fields = line.Split('\t');
                if (fields.Length < 10 || fields[0].Contains("-") || fields[0].Contains(".")) continue;
                words.Add(fields);
            }
        }
        if (counts.Count == 0) return new string[0];
        return new[] { counts.OrderByDescending(p => p.Value).ThenBy(p => p.Key, StringComparer.Ordinal).First().Key };
    }

    static readonly System.Text.RegularExpressions.Regex Word = new System.Text.RegularExpressions.Regex(@"\p{L}+['\u2019]|\p{L}+(?:-\p{L}+)*");

    static Dictionary<string, int> Counts(string[] said)
    {
        Dictionary<string, int> counts = new Dictionary<string, int>(StringComparer.Ordinal);
        foreach (string sentence in said)
        {
            foreach (System.Text.RegularExpressions.Match match in Word.Matches(sentence.ToLowerInvariant()))
            {
                int n; counts.TryGetValue(match.Value, out n); counts[match.Value] = n + 1;
            }
        }
        return counts;
    }

    // What the other language says for an English sentence: the translation Tatoeba gives it; when it gives more than
    // one, the one whose rarest word the language says the most ("Nein." before "Noe."), then the one said most often
    public static string Phrase(string[] english, string[] other, string asked)
    {
        Dictionary<string, int> words = Counts(other);
        Dictionary<string, int> said = new Dictionary<string, int>(StringComparer.Ordinal);
        List<string> found = new List<string>();
        for (int i = 0; i < english.Length && i < other.Length; i++)
        {
            string theirs = other[i].Trim();
            int n; said.TryGetValue(theirs, out n); said[theirs] = n + 1;
            if (english[i].Trim() == asked) found.Add(theirs);
        }
        if (found.Count == 0) return null;
        Func<string, int> rarest = s =>
        {
            int least = int.MaxValue;
            foreach (System.Text.RegularExpressions.Match match in Word.Matches(s.ToLowerInvariant())) { int n; words.TryGetValue(match.Value, out n); least = Math.Min(least, n); }
            return least == int.MaxValue ? 0 : least;
        };
        return found.Distinct(StringComparer.Ordinal).OrderByDescending(rarest).ThenByDescending(s => said[s]).ThenBy(s => s.Length).ThenBy(s => s, StringComparer.Ordinal).First();
    }

    // How many short pairs a word of the other language is met in, and in how many of them the English side has one of
    // the English words given ("ik" with "I" or "me")
    public static int[] With(string[] english, string[] other, string[] asked, string word, int longest)
    {
        HashSet<string> wanted = new HashSet<string>(asked, StringComparer.Ordinal);
        int together = 0, seen = 0;
        for (int i = 0; i < english.Length && i < other.Length; i++)
        {
            List<string> theirs = Word.Matches(other[i].ToLowerInvariant()).Cast<System.Text.RegularExpressions.Match>().Select(m => m.Value).ToList();
            if (theirs.Count > longest || !theirs.Contains(word)) continue;
            seen++;
            if (Word.Matches(english[i].ToLowerInvariant()).Cast<System.Text.RegularExpressions.Match>().Any(m => wanted.Contains(m.Value))) together++;
        }
        return new[] { together, seen };
    }

    // The word of the other language met where an English word is ("of": "von"): among the words given, the one in
    // the most short pairs with it, weighed by how often it is with it (with it in many pairs, and in most of its own)
    public static string Aligned(string[] english, string[] other, string asked, IEnumerable<string> words, int least, int longest)
    {
        HashSet<string> candidates = new HashSet<string>(words, StringComparer.Ordinal);
        Dictionary<string, int> together = new Dictionary<string, int>(StringComparer.Ordinal);
        Dictionary<string, int> seen = new Dictionary<string, int>(StringComparer.Ordinal);
        for (int i = 0; i < english.Length && i < other.Length; i++)
        {
            List<string> theirs = Word.Matches(other[i].ToLowerInvariant()).Cast<System.Text.RegularExpressions.Match>().Select(m => m.Value).ToList();
            if (theirs.Count > longest) continue;
            bool has = Word.Matches(english[i].ToLowerInvariant()).Cast<System.Text.RegularExpressions.Match>().Any(m => m.Value == asked);
            foreach (string word in theirs.Distinct(StringComparer.Ordinal))
            {
                if (!candidates.Contains(word)) continue;
                int n; seen.TryGetValue(word, out n); seen[word] = n + 1;
                if (has) { together.TryGetValue(word, out n); together[word] = n + 1; }
            }
        }
        KeyValuePair<string, int> best = together.Where(p => p.Value >= least)
            .OrderByDescending(p => (double) p.Value * p.Value / seen[p.Key]).ThenBy(p => p.Key, StringComparer.Ordinal).FirstOrDefault();
        return best.Key;
    }

    // For each word of one side, the word of the other side met where it is, among the words given ("klein": "small"),
    // as Aligned scores it (in the most short pairs with it, weighed by how often it is with it), all at once: one pass
    // over the pairs. A word with no word given met with it at least so many times has none
    public static Dictionary<string, string> AlignedEach(string[] from, string[] to, IEnumerable<string> asked, IEnumerable<string> words, int least, int longest)
    {
        HashSet<string> wanted = new HashSet<string>(asked, StringComparer.Ordinal);
        HashSet<string> candidates = new HashSet<string>(words, StringComparer.Ordinal);
        Dictionary<string, int> seen = new Dictionary<string, int>(StringComparer.Ordinal);
        Dictionary<string, Dictionary<string, int>> together = new Dictionary<string, Dictionary<string, int>>(StringComparer.Ordinal);
        for (int i = 0; i < from.Length && i < to.Length; i++)
        {
            List<string> theirs = Word.Matches(to[i].ToLowerInvariant()).Cast<System.Text.RegularExpressions.Match>().Select(m => m.Value).ToList();
            if (theirs.Count > longest) continue;
            List<string> ours = Word.Matches(from[i].ToLowerInvariant()).Cast<System.Text.RegularExpressions.Match>().Select(m => m.Value).Distinct(StringComparer.Ordinal).Where(w => wanted.Contains(w)).ToList();
            foreach (string word in theirs.Distinct(StringComparer.Ordinal))
            {
                if (!candidates.Contains(word)) continue;
                int n; seen.TryGetValue(word, out n); seen[word] = n + 1;
                foreach (string mine in ours)
                {
                    Dictionary<string, int> with;
                    if (!together.TryGetValue(mine, out with)) { with = new Dictionary<string, int>(StringComparer.Ordinal); together[mine] = with; }
                    with.TryGetValue(word, out n); with[word] = n + 1;
                }
            }
        }
        Dictionary<string, string> found = new Dictionary<string, string>(StringComparer.Ordinal);
        foreach (KeyValuePair<string, Dictionary<string, int>> pair in together)
        {
            KeyValuePair<string, int> best = pair.Value.Where(p => p.Value >= least)
                .OrderByDescending(p => (double) p.Value * p.Value / seen[p.Key]).ThenBy(p => p.Key, StringComparer.Ordinal).FirstOrDefault();
            if (best.Key != null) found[pair.Key] = best.Key;
        }
        return found;
    }

    // The words of the other language met where some English words are, one after the other ("at least": "au moins",
    // "mindestens"): among the runs of one to so many words of the other sentence, the one in the most short pairs with
    // them, weighed by how often it is with them, as Aligned; a run is kept only when it says more than the words in it
    // (a longer run wins over a shorter one in it only when it is with them nearly as often)
    public static string AlignedRun(string[] english, string[] other, string asked, int most, int least, int longest)
    {
        string[] wanted = asked.ToLowerInvariant().Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries);
        Dictionary<string, int> together = new Dictionary<string, int>(StringComparer.Ordinal);
        Dictionary<string, int> seen = new Dictionary<string, int>(StringComparer.Ordinal);
        for (int i = 0; i < english.Length && i < other.Length; i++)
        {
            List<string> theirs = Word.Matches(other[i].ToLowerInvariant()).Cast<System.Text.RegularExpressions.Match>().Select(m => m.Value).ToList();
            if (theirs.Count > longest) continue;
            List<string> ours = Word.Matches(english[i].ToLowerInvariant()).Cast<System.Text.RegularExpressions.Match>().Select(m => m.Value).ToList();
            bool has = false;
            for (int k = 0; k + wanted.Length <= ours.Count && !has; k++)
            {
                has = true;
                for (int j = 0; j < wanted.Length; j++) { if (ours[k + j] != wanted[j]) { has = false; break; } }
            }
            HashSet<string> runs = new HashSet<string>(StringComparer.Ordinal);
            for (int k = 0; k < theirs.Count; k++)
            {
                for (int n = 1; n <= most && k + n <= theirs.Count; n++) { runs.Add(string.Join(" ", theirs.Skip(k).Take(n))); }
            }
            foreach (string run in runs)
            {
                int c; seen.TryGetValue(run, out c); seen[run] = c + 1;
                if (has) { together.TryGetValue(run, out c); together[run] = c + 1; }
            }
        }
        List<KeyValuePair<string, double>> scored = together.Where(p => p.Value >= least)
            .Select(p => new KeyValuePair<string, double>(p.Key, (double) p.Value * p.Value / seen[p.Key])).ToList();
        if (scored.Count == 0) { return null; }
        KeyValuePair<string, double> best = scored.OrderByDescending(p => p.Value).ThenBy(p => p.Key, StringComparer.Ordinal).First();
        // (a longer run holding the best one, with it nearly as often: "au moins" over "moins")
        foreach (KeyValuePair<string, double> longer in scored.Where(p => p.Key.Split(' ').Length > best.Key.Split(' ').Length && (" " + p.Key + " ").Contains(" " + best.Key + " "))
            .OrderByDescending(p => p.Key.Split(' ').Length).ThenByDescending(p => p.Value).ThenBy(p => p.Key, StringComparer.Ordinal))
        {
            if (together[longer.Key] >= 0.8 * together[best.Key]) { return longer.Key; }
        }
        return best.Key;
    }

    // The words the other language opens its sentences with where English opens them with some words ("Actually":
    // "eigentlich", "in realta", "de hecho"): among the runs of one to so many words a sentence of the other language
    // starts with, those met at least so many times where the English sentence starts with them, weighed by how often
    // they start any sentence (with them in many pairs, and in most of its own: at least as often as the root of how
    // many sentences they start); a run that only adds a word to a shorter one is not one of them unless it is with them
    // nearly as often ("in realta", not "in"; "en realidad", not "en realidad soy"). The best first, at most so many
    public static string[] Openings(string[] english, string[] other, string opening, int most, int least, int count)
    {
        string[] wanted = opening.ToLowerInvariant().Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries);
        Dictionary<string, int> together = new Dictionary<string, int>(StringComparer.Ordinal);
        Dictionary<string, int> seen = new Dictionary<string, int>(StringComparer.Ordinal);
        for (int i = 0; i < english.Length && i < other.Length; i++)
        {
            List<string> theirs = Word.Matches(other[i].ToLowerInvariant()).Cast<System.Text.RegularExpressions.Match>().Select(m => m.Value).ToList();
            if (theirs.Count == 0) continue;
            List<string> ours = Word.Matches(english[i].ToLowerInvariant()).Cast<System.Text.RegularExpressions.Match>().Select(m => m.Value).ToList();
            bool has = ours.Count >= wanted.Length;
            for (int j = 0; has && j < wanted.Length; j++) { if (ours[j] != wanted[j]) { has = false; } }
            for (int n = 1; n <= most && n <= theirs.Count; n++)
            {
                string run = string.Join(" ", theirs.Take(n));
                int c; seen.TryGetValue(run, out c); seen[run] = c + 1;
                if (has) { together.TryGetValue(run, out c); together[run] = c + 1; }
            }
        }
        Func<string, int> with = run => { int c; together.TryGetValue(run, out c); return c; };
        List<string> kept = new List<string>();
        foreach (KeyValuePair<string, int> pair in together)
        {
            if (pair.Value < least || (double) pair.Value * pair.Value < seen[pair.Key]) continue;
            string[] words = pair.Key.Split(' ');
            // (a word added to a shorter run met with them much more often)
            if (words.Length > 1 && with(string.Join(" ", words.Take(words.Length - 1))) * 0.8 > pair.Value) continue;
            // (a shorter run that a longer one holds, met with them nearly as often)
            if (together.Any(p => p.Key.StartsWith(pair.Key + " ", StringComparison.Ordinal) && p.Value >= 0.8 * pair.Value)) continue;
            kept.Add(pair.Key);
        }
        return kept.OrderByDescending(r => (double) with(r) * with(r) / seen[r]).ThenBy(r => r, StringComparer.Ordinal).Take(count).ToArray();
    }

    // The two words of the other language met where two English words are said together, the first before the second
    // ("neither ... nor": "weder ... noch", "ni ... ni"): among the words given, the pair, in the order said, in the most
    // short pairs with them, weighed by how often it is with them, as Aligned; the same word twice when the language
    // says it twice. Null when no pair is with them so often
    public static string[] AlignedPair(string[] english, string[] other, string first, string second, IEnumerable<string> words, int least, int longest)
    {
        HashSet<string> candidates = new HashSet<string>(words, StringComparer.Ordinal);
        Dictionary<string, int> together = new Dictionary<string, int>(StringComparer.Ordinal);
        Dictionary<string, int> seen = new Dictionary<string, int>(StringComparer.Ordinal);
        for (int i = 0; i < english.Length && i < other.Length; i++)
        {
            List<string> theirs = Word.Matches(other[i].ToLowerInvariant()).Cast<System.Text.RegularExpressions.Match>().Select(m => m.Value).ToList();
            if (theirs.Count > longest) continue;
            List<string> found = theirs.Where(w => candidates.Contains(w)).ToList();
            if (found.Count < 2) continue;
            List<string> ours = Word.Matches(english[i].ToLowerInvariant()).Cast<System.Text.RegularExpressions.Match>().Select(m => m.Value).ToList();
            int at = ours.IndexOf(first);
            bool has = at >= 0 && ours.LastIndexOf(second) > at;
            HashSet<string> pairs = new HashSet<string>(StringComparer.Ordinal);
            for (int j = 0; j < found.Count; j++)
            {
                for (int k = j + 1; k < found.Count; k++) { pairs.Add(found[j] + " " + found[k]); }
            }
            foreach (string pair in pairs)
            {
                int c; seen.TryGetValue(pair, out c); seen[pair] = c + 1;
                if (has) { together.TryGetValue(pair, out c); together[pair] = c + 1; }
            }
        }
        KeyValuePair<string, int> best = together.Where(p => p.Value >= least)
            .OrderByDescending(p => (double) p.Value * p.Value / seen[p.Key]).ThenBy(p => p.Key, StringComparer.Ordinal).FirstOrDefault();
        return best.Key == null ? null : best.Key.Split(' ');
    }
}
