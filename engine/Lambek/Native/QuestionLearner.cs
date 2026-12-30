// Learning to read questions about the world from questions and their answers: what LambekQuestions (Questions.cs) reads
// with is found here, by tools/Learn-LambekQuestions.ps1. Nothing here runs when Lambek answers.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;

// A question and its answer, to learn from
public sealed class LambekQuestionExample
{
    public string Id;
    public string Text;
    public LambekQuestionPart[] Parts;
    // "n": the things; "t": a day, a month or a year; "c": a number (how many, or a year); "b": yes or no
    public char Type;
    public string[] Answer;

    // Neither right nor wrong: another day of the same year or a year away (two countries, two calendars, two ways to
    // count the years before our era), one of the two authors, the city where the country was meant
    public bool Near(LambekWorld world, LambekMeant said)
    {
        if (Answer.Length == 0) { return false; }
        if (Type != 'n')
        {
            int one, other;
            return said.Type == 't' && int.TryParse(LambekWorld.YearOf(said.Said), out one) && int.TryParse(LambekWorld.YearOf(Answer[0]), out other) && Math.Abs(Math.Abs(one) - Math.Abs(other)) <= 1;
        }
        if (Type != 'n' || said.Type != 'n') { return false; }
        return Answer.All(x => Array.IndexOf(said.Things, x) >= 0) || (said.Things.Length == 1 && Answer.Any(x => Array.IndexOf(world.Follow(said.Things[0], "+P17"), x) >= 0));
    }

    public bool Same(LambekMeant said)
    {
        if (Answer.Length == 0) { return false; }
        if (Type == 'n') { return said.Type == 'n' && said.Things.Length == Answer.Length && said.Things.All(x => Array.IndexOf(Answer, x) >= 0); }
        if (Type == 'c') { return (said.Type == 'c' && said.Said == Answer[0]) || (said.Type == 't' && LambekWorld.YearOf(said.Said) == Answer[0]); }
        // (as far as both go: the year alone is right for a day of that year, another day never is)
        return said.Type == 't' && (said.Said == Answer[0] || said.Said.StartsWith(Answer[0] + "-", StringComparison.Ordinal) || Answer[0].StartsWith(said.Said + "-", StringComparison.Ordinal));
    }
}

// Finds the types and the meanings of the words of a language from questions and their answers. Three steps:
//   1. every way the facts give the answer of a question from the things it names, and which word goes with which
//      relation over all the questions (expectation-maximisation, each question sharing one count between its ways);
//   2. the questions reduced to s with these meanings on either side of the word: the readings that give the answer
//      say how often each word has each type;
//   3. the judge: the strict reader answers the questions it learned from; a meaning wrong more than once in ten, or
//      right less than three times, goes out, the worst first, until nothing moves. Only what proved itself is kept.
public sealed class LambekQuestionLearner
{
    readonly LambekWorld world;
    readonly LambekQuestionExample[] examples;
    readonly Dictionary<string, int> said = new Dictionary<string, int>(StringComparer.Ordinal);
    readonly Dictionary<string, Dictionary<string, double>> may = new Dictionary<string, Dictionary<string, double>>(StringComparer.Ordinal);
    readonly Dictionary<string, Dictionary<string, double>> count = new Dictionary<string, Dictionary<string, double>>(StringComparer.Ordinal);
    readonly Dictionary<string, double> total = new Dictionary<string, double>(StringComparer.Ordinal);
    readonly Dictionary<string, Dictionary<char, int>> asks = new Dictionary<string, Dictionary<char, int>>(StringComparer.Ordinal);
    readonly Dictionary<string, Dictionary<string, double>> with = new Dictionary<string, Dictionary<string, double>>(StringComparer.Ordinal);
    readonly Dictionary<string, Dictionary<string, double>> gave = new Dictionary<string, Dictionary<string, double>>(StringComparer.Ordinal);
    readonly Dictionary<string, Dictionary<string, double>> sees = new Dictionary<string, Dictionary<string, double>>(StringComparer.Ordinal);
    readonly Dictionary<string, double> everywhere = new Dictionary<string, double>(StringComparer.Ordinal);
    double reduced;
    readonly Dictionary<string, Dictionary<string, double>> wanted = new Dictionary<string, Dictionary<string, double>>(StringComparer.Ordinal);
    readonly Dictionary<string, Dictionary<string, double>> genders = new Dictionary<string, Dictionary<string, double>>(StringComparer.Ordinal);
    readonly HashSet<string> ranked = new HashSet<string>(StringComparer.Ordinal);
    readonly HashSet<string> refused = new HashSet<string>(StringComparer.Ordinal);
    // What was put in order, by the answers of this language: right, wrong. The facts are the same in every language, so
    // the languages judge it together (tools/Learn-LambekQuestions.ps1)
    public readonly Dictionary<string, int[]> Ordered = new Dictionary<string, int[]>(StringComparer.Ordinal);
    // The orders the languages proved together; none given, this language alone is counted
    public string[] Allowed;
    public readonly List<string> Log = new List<string>();
    // What a word must reach to be read: how often it has that meaning, how often it says nothing
    public double Share = 0.15;
    public double Silence = 0.3;
    public int Least = 3;
    public double Wrong = 0.1;

    const string Quiet = "0";

    // The words that name a property (word -> meanings): Wikidata's own names, a proof the questions need not repeat
    public readonly Dictionary<string, string[]> Named = new Dictionary<string, string[]>(StringComparer.Ordinal);
    bool Names(string word, string meaning) { string[] of; return Named.TryGetValue(word, out of) && Array.IndexOf(of, meaning) >= 0; }

    public LambekQuestionLearner(LambekWorld world, LambekQuestionExample[] examples) { this.world = world; this.examples = examples.Where(x => x.Parts != null).ToArray(); }

    static IEnumerable<string> Words(LambekQuestionExample example) { return example.Parts.Where(x => x.Key != null).Select(x => x.Key).Distinct(StringComparer.Ordinal); }

    readonly Dictionary<string, Dictionary<string, double>> between = new Dictionary<string, Dictionary<string, double>>(StringComparer.Ordinal);
    readonly HashSet<string> heavy = new HashSet<string>(StringComparer.Ordinal);
    readonly HashSet<string> small = new HashSet<string>(StringComparer.Ordinal);

    // What a word is, over all the questions it is in: one reading of one sentence may be wrong
    void Weigh()
    {
        foreach (IGrouping<string, LambekQuestionPart> word in examples.SelectMany(x => x.Parts).Where(x => x.Key != null).GroupBy(x => x.Key, StringComparer.Ordinal))
        {
            double all = word.Count();
            if (word.Count(x => x.Rank || x.Compares) >= 0.3 * all)
            {
                bool rank = word.Count(x => x.Rank) >= word.Count(x => x.Compares);
                heavy.Add(word.Key);
                foreach (LambekQuestionPart part in word) { part.Weighs = true; part.Small = false; part.Rank = rank; part.Compares = !rank; }
            }
            if (word.Count(x => x.Small) >= 0.5 * all) { small.Add(word.Key); }
        }
    }

    // The small word nearest to what a word takes, on the way to it: "-" when there is none
    public static string Link(LambekQuestionPart[] parts, int from, char side)
    {
        string link = "-";
        int step = side == 'R' ? 1 : -1, name = from + step;
        while (name >= 0 && name < parts.Length && parts[name].Things == null) { if (side == 'R' && parts[name].Preposition) { link = parts[name].Key; } name += step; }
        // (the verb at the end, "von Zorg geschrieben": the word before the name)
        if (side == 'L') { for (int i = name - 1; i >= 0 && parts[i].Things == null && (parts[i].Small || parts[i].Preposition); i--) { if (parts[i].Preposition) { link = parts[i].Key; break; } } }
        return link;
    }

    // ---- 1. The ways to the answer ----

    IEnumerable<KeyValuePair<string, LambekMeant>> Steps(LambekMeant from)
    {
        SortedSet<string> relations = new SortedSet<string>(StringComparer.Ordinal);
        foreach (string id in from.Things)
        {
            foreach (KeyValuePair<string, string[]> x in world.Outs(id)) { relations.Add("+" + x.Key); }
            foreach (KeyValuePair<string, string[]> x in world.Ins(id)) { relations.Add("-" + x.Key); }
            if (from.Things.Length == 1) { foreach (string x in world.DayProperties(id)) { relations.Add("t:" + x); } }
        }
        foreach (string relation in relations)
        {
            LambekMeant gave = LambekQuestions.Apply(world, relation, from);
            if (gave != null) { yield return new KeyValuePair<string, LambekMeant>(relation, gave); }
        }
    }

    // How many, the ones of a kind, the first, the last: what is done with a set
    IEnumerable<KeyValuePair<string[], LambekMeant>> Ends(string[] way, LambekMeant set, bool ranks)
    {
        yield return new KeyValuePair<string[], LambekMeant>(way.Concat(new[] { "count" }).ToArray(), LambekQuestions.Apply(world, "count", set));
        if (set.Things.Length < 2) { yield break; }
        foreach (KeyValuePair<string[], LambekMeant> one in Chosen(way, set, ranks)) { yield return one; }
        foreach (string kind in KindsIn(set))
        {
            LambekMeant kept = LambekQuestions.Apply(world, "k:" + kind, set);
            if (kept == null || kept.Things.Length == set.Things.Length) { continue; }
            string[] to = way.Concat(new[] { "k:" + kind }).ToArray();
            yield return new KeyValuePair<string[], LambekMeant>(to, kept);
            yield return new KeyValuePair<string[], LambekMeant>(to.Concat(new[] { "count" }).ToArray(), LambekQuestions.Apply(world, "count", kept));
            foreach (KeyValuePair<string[], LambekMeant> one in Chosen(to, kept, ranks)) { yield return one; }
        }
    }

    readonly Dictionary<string, string[]> kindsIn = new Dictionary<string, string[]>(StringComparer.Ordinal);
    readonly Dictionary<string, string[]> measuresIn = new Dictionary<string, string[]>(StringComparer.Ordinal);
    string[] Within(Dictionary<string, string[]> kept, LambekMeant set, Func<string, IEnumerable<string>> of)
    {
        string[] found;
        if (set.Things.Length > 40 && kept.TryGetValue(set.Key, out found)) { return found; }
        found = set.Things.SelectMany(of).Distinct(StringComparer.Ordinal).OrderBy(x => x, StringComparer.Ordinal).ToArray();
        if (set.Things.Length > 40) { kept[set.Key] = found; }
        return found;
    }
    string[] KindsIn(LambekMeant set) { return Within(kindsIn, set, world.KindsOf); }

    // The first, the last, the largest, the smallest, then the k-th when the question has a rank
    IEnumerable<KeyValuePair<string[], LambekMeant>> Chosen(string[] way, LambekMeant set, bool ranks)
    {
        if (set.Things.Length < 2) { yield break; }
        foreach (string choice in new[] { "min", "max" }.Concat(Within(measuresIn, set, world.MeasureProperties).SelectMany(x => new[] { "min:" + x, "max:" + x })))
        {
            LambekMeant one = LambekQuestions.Apply(world, choice, set);
            if (one == null) { continue; }
            string[] to = way.Concat(new[] { choice }).ToArray();
            yield return new KeyValuePair<string[], LambekMeant>(to, one);
            if (!ranks || choice.Length == 3) { continue; }
            for (int k = 2; k <= 9; k++) { LambekMeant next = LambekQuestions.Apply(world, "o" + k, one); if (next != null) { yield return new KeyValuePair<string[], LambekMeant>(to.Concat(new[] { "o" + k }).ToArray(), next); } }
        }
        if (!ranks) { yield break; }
        for (int k = 2; k <= 9; k++) { LambekMeant one = LambekQuestions.Apply(world, "min" + k, set); if (one != null) { yield return new KeyValuePair<string[], LambekMeant>(way.Concat(new[] { "min" + k }).ToArray(), one); } }
    }

    IEnumerable<KeyValuePair<string[], LambekMeant>> Ways(LambekQuestionExample example)
    {
        bool ranks = example.Parts.Any(x => x.Rank || x.Describes);
        List<List<KeyValuePair<string, LambekMeant>>> each = new List<List<KeyValuePair<string, LambekMeant>>>();
        foreach (LambekQuestionPart part in example.Parts.Where(x => x.Things != null).Take(3))
        {
            List<KeyValuePair<string, LambekMeant>> own = new List<KeyValuePair<string, LambekMeant>>();
            foreach (string thing in part.Things) { own.AddRange(Steps(LambekMeant.Of(new[] { thing }))); }
            each.Add(own);
            foreach (KeyValuePair<string, LambekMeant> one in own)
            {
                string[] way = { one.Key };
                yield return new KeyValuePair<string[], LambekMeant>(way, one.Value);
                if (one.Value.Type != 'n') { continue; }
                foreach (KeyValuePair<string[], LambekMeant> end in Ends(way, one.Value, ranks)) { yield return end; }
                if (one.Value.Things.Length > 2) { continue; }
                foreach (KeyValuePair<string, LambekMeant> next in Steps(one.Value))
                {
                    if (next.Key[0] == '-') { continue; }
                    yield return new KeyValuePair<string[], LambekMeant>(new[] { one.Key, next.Key }, next.Value);
                }
            }
        }
        for (int a = 0; a < each.Count; a++)
        {
            for (int b = 0; b < each.Count; b++)
            {
                if (a == b) { continue; }
                foreach (KeyValuePair<string, LambekMeant> x in each[a])
                {
                    if (x.Value.Type != 'n') { continue; }
                    HashSet<string> left = new HashSet<string>(x.Value.Things, StringComparer.Ordinal);
                    foreach (KeyValuePair<string, LambekMeant> y in each[b])
                    {
                        if (y.Value.Type != 'n') { continue; }
                        string[] both = y.Value.Things.Where(left.Contains).ToArray();
                        if (both.Length == 0) { continue; }
                        if (a < b)
                        {
                            LambekMeant set = LambekMeant.Of(both);
                            string[] way = { x.Key, y.Key };
                            yield return new KeyValuePair<string[], LambekMeant>(way, set);
                            foreach (KeyValuePair<string[], LambekMeant> end in Ends(way, set, ranks)) { yield return end; }
                        }
                        string[] rest = x.Value.Things.Except(both, StringComparer.Ordinal).ToArray();
                        if (rest.Length > 0 && rest.Length <= 3) { yield return new KeyValuePair<string[], LambekMeant>(new[] { x.Key, y.Key, "not" }, LambekMeant.Of(rest)); }
                    }
                }
            }
        }
    }

    static void Bump<T>(Dictionary<string, Dictionary<T, double>> into, string key, T what, double by)
    {
        Dictionary<T, double> of;
        if (!into.TryGetValue(key, out of)) { of = new Dictionary<T, double>(); into[key] = of; }
        double old;
        of.TryGetValue(what, out old);
        of[what] = old + by;
    }

    static double At(Dictionary<string, Dictionary<string, double>> of, string key, string what)
    {
        Dictionary<string, double> found;
        double value;
        return of.TryGetValue(key, out found) && found.TryGetValue(what, out value) ? value : 0;
    }

    void Align()
    {
        List<string[]> words = new List<string[]>();
        List<string[][]> ways = new List<string[][]>();
        foreach (LambekQuestionExample example in examples)
        {
            foreach (LambekQuestionPart part in example.Parts) { if (part.Rank || part.Describes) { ranked.Add(part.Key); } }
            foreach (string word in Words(example)) { int n; said.TryGetValue(word, out n); said[word] = n + 1; }
            Dictionary<string, string[]> right = new Dictionary<string, string[]>(StringComparer.Ordinal);
            HashSet<char> types = new HashSet<char>();
            foreach (KeyValuePair<string[], LambekMeant> way in Ways(example)) { if (example.Same(way.Value)) { right[string.Join(" ", way.Key)] = way.Key; types.Add(way.Value.Type); } }
            // (a number that is a year and not a count wants a day)
            char type = example.Type != 'c' ? example.Type : types.Count == 1 ? types.First() : ' ';
            if (type != ' ')
            {
                foreach (string opening in LambekQuestions.Opens(example.Parts))
                {
                    Dictionary<char, int> of;
                    if (!asks.TryGetValue(opening, out of)) { of = new Dictionary<char, int>(); asks[opening] = of; }
                    int n; of.TryGetValue(type, out n); of[type] = n + 1;
                }
            }
            if (type == 'n')
            {
                foreach (string kind in example.Answer.SelectMany(world.KindsOf).Where(x => x != "value").Distinct(StringComparer.Ordinal)) { foreach (string opening in LambekQuestions.Opens(example.Parts)) { Bump(wanted, opening, kind, 1); } }
            }
            if (right.Count == 0) { continue; }
            words.Add(Words(example).ToArray());
            ways.Add(right.OrderBy(x => x.Key, StringComparer.Ordinal).Select(x => x.Value).ToArray());
        }
        double all = said.Values.Sum();
        Func<string, double> anywhere = w => said[w] / all;
        double[][] sure = ways.Select(x => Enumerable.Repeat(1.0 / x.Length, x.Length).ToArray()).ToArray();
        Dictionary<string, Dictionary<string, double>> gives = new Dictionary<string, Dictionary<string, double>>(StringComparer.Ordinal);
        Func<string[], string, double> chance = (way, word) => { double sum = anywhere(word) * 0.5; foreach (string atom in way) { sum += At(gives, atom, word) * 0.5 / way.Length; } return sum; };
        for (int turn = 0; turn < 12; turn++)
        {
            Dictionary<string, Dictionary<string, double>> counts = new Dictionary<string, Dictionary<string, double>>(StringComparer.Ordinal);
            Dictionary<string, double> used = new Dictionary<string, double>(StringComparer.Ordinal);
            for (int q = 0; q < ways.Count; q++)
            {
                for (int w = 0; w < ways[q].Length; w++)
                {
                    double p = sure[q][w];
                    if (p < 1e-4) { continue; }
                    string[] way = ways[q][w];
                    foreach (string atom in way) { double old; used.TryGetValue(atom, out old); used[atom] = old + p; }
                    foreach (string word in words[q])
                    {
                        double z = turn == 0 ? 0 : chance(way, word);
                        foreach (string atom in way)
                        {
                            double x = turn == 0 ? 1.0 / way.Length : At(gives, atom, word) * 0.5 / way.Length / z;
                            if (x > 1e-4) { Bump(counts, atom, word, p * x); }
                        }
                    }
                }
            }
            double sum = used.Values.Sum();
            gives = counts.ToDictionary(x => x.Key, x => { double z = x.Value.Values.Sum() + 5; return x.Value.ToDictionary(y => y.Key, y => y.Value / z, StringComparer.Ordinal); }, StringComparer.Ordinal);
            for (int q = 0; q < ways.Count; q++)
            {
                double[] logs = ways[q].Select(way => words[q].Sum(word => Math.Log(chance(way, word))) + way.Sum(atom => { double u; return used.TryGetValue(atom, out u) ? Math.Log(u / sum) : -12; })).ToArray();
                double most = logs.Max();
                double[] e = logs.Select(x => Math.Exp(x - most)).ToArray();
                double whole = e.Sum();
                sure[q] = e.Select(x => x / whole).ToArray();
            }
        }
        for (int q = 0; q < ways.Count; q++)
        {
            for (int w = 0; w < ways[q].Length; w++)
            {
                if (sure[q][w] < 0.05) { continue; }
                foreach (string word in words[q])
                {
                    double z = chance(ways[q][w], word);
                    foreach (string atom in ways[q][w])
                    {
                        double x = sure[q][w] * At(gives, atom, word) * 0.5 / ways[q][w].Length / z;
                        if (x > 0.2 && (ranked.Contains(word) || !LambekQuestions.IsRank(atom))) { Bump(may, word, atom, x); }
                    }
                }
            }
        }
        foreach (string word in may.Keys.ToArray())
        {
            Dictionary<string, double> kept = may[word].Where(x => x.Value >= 1.5 && x.Value / said[word] >= 0.02).ToDictionary(x => x.Key, x => x.Value / said[word], StringComparer.Ordinal);
            if (kept.Count == 0) { may.Remove(word); } else { may[word] = kept; }
        }
        foreach (KeyValuePair<string, string[]> word in Named)
        {
            if (!said.ContainsKey(word.Key)) { continue; }
            foreach (string meaning in word.Value) { if (At(may, word.Key, meaning) < 0.3) { Bump(may, word.Key, meaning, 0.3 - At(may, word.Key, meaning)); } }
        }
        Log.Add("questions " + examples.Length + ", with a way to the answer " + ways.Count + ", words with a meaning to try " + may.Count);
    }

    // ---- 2. The reductions ----

    double Weight(string word, string entry)
    {
        double all;
        if (total.TryGetValue(word, out all) && all > 0) { return Math.Log((At(count, word, entry) + 0.05) / (all + 0.5)); }
        double first = entry == "Lone" ? -1.5 : entry == Quiet ? (may.ContainsKey(word) ? -1.5 : -0.7) : entry[0] == 'J' ? -1.5 : Math.Log(may[word][entry.Substring(1)]) - 1.2;
        return total.Count > 0 ? first - 3 : first;
    }

    IEnumerable<KeyValuePair<string, double>> Tried(LambekQuestionPart part)
    {
        Dictionary<string, double> of;
        if (part.Rank) { yield return new KeyValuePair<string, double>("Lone", Weight(part.Key, "Lone")); }
        if (may.TryGetValue(part.Key, out of))
        {
            foreach (string atom in of.Keys.OrderBy(x => x, StringComparer.Ordinal))
            {
                if (atom == "not" || !LambekQuestions.Fits(part, atom)) { continue; }
                yield return new KeyValuePair<string, double>("R" + atom, Weight(part.Key, "R" + atom));
                yield return new KeyValuePair<string, double>("L" + atom, Weight(part.Key, "L" + atom));
            }
        }
        if (part.Joins) { yield return new KeyValuePair<string, double>("Jand", Weight(part.Key, "Jand")); }
        if (part.Negates || (of != null && of.ContainsKey("not"))) { yield return new KeyValuePair<string, double>("Jnot", Weight(part.Key, "Jnot")); }
    }

    void Reduce(int passes)
    {
        foreach (Dictionary<string, Dictionary<string, double>> kept in new[] { with, gave, between, sees, genders }) { kept.Clear(); }
        everywhere.Clear();
        reduced = 0;
        LambekQuestions reader = new LambekQuestions();
        for (int pass = 0; pass < passes; pass++)
        {
            Dictionary<string, Dictionary<string, double>> seen = new Dictionary<string, Dictionary<string, double>>(StringComparer.Ordinal);
            int right = 0;
            foreach (LambekQuestionExample example in examples)
            {
                LambekQuestionReading best = reader.Chart(world, example.Parts, x => Weight(x.Key, Quiet), Tried).FirstOrDefault(x => example.Same(x.Answer));
                if (best == null) { continue; }
                right++;
                if (pass == passes - 1)
                {
                    reduced++;
                    HashSet<string> kinds = LambekQuestions.KindsAt(world, best);
                    foreach (string kind in kinds) { double n; everywhere.TryGetValue(kind, out n); everywhere[kind] = n + 1; }
                    foreach (string word in Words(example)) { foreach (string kind in kinds) { Bump(sees, word, kind, 1); } }
                }
                Dictionary<int, string> does = new Dictionary<int, string>();
                foreach (LambekQuestionStep step in best.Steps)
                {
                    if (step.Part < 0) { continue; }
                    does[step.Part] = step.Side + step.Meaning;
                    if (pass == passes - 1 && (step.Side == 'R' || step.Side == 'L') && step.After.Type == 'n')
                    {
                        string[] kinds = step.After.Things.SelectMany(world.KindsOf).Distinct(StringComparer.Ordinal).ToArray();
                        foreach (string gender in step.After.Things.SelectMany(world.GendersOf).Distinct(StringComparer.Ordinal)) { Bump(genders, example.Parts[step.Part].Key + "\t" + step.Side + step.Meaning, gender, 1); }
                        foreach (string kind in kinds) { Bump(gave, example.Parts[step.Part].Key + "\t" + step.Side + step.Meaning, kind, 1); }
                    }
                    if (pass < passes - 1 || step.Side == 'T' || step.Side == 'J' || step.Before.Things.Length > 3) { continue; }
                    if (step.Before.Things.Length == 1 && best.Steps.Any(x => x.Side == 'T' && x.Thing == step.Before.Things[0])) { Bump(between, example.Parts[step.Part].Key + "\t" + step.Side + step.Meaning, Link(example.Parts, step.Part, step.Side), 1); }
                    foreach (string kind in step.Before.Things.SelectMany(world.KindsOf).Distinct(StringComparer.Ordinal)) { Bump(with, example.Parts[step.Part].Key + "\t" + step.Side + step.Meaning, kind, 1); }
                }
                for (int i = 0; i < example.Parts.Length; i++)
                {
                    if (example.Parts[i].Key == null) { continue; }
                    string entry;
                    Bump(seen, example.Parts[i].Key, does.TryGetValue(i, out entry) ? entry : Quiet, 1);
                }
            }
            count.Clear();
            total.Clear();
            foreach (KeyValuePair<string, Dictionary<string, double>> word in seen) { count[word.Key] = word.Value; total[word.Key] = word.Value.Values.Sum(); }
            Log.Add("pass " + (pass + 1) + ": a reduction to the answer for " + right);
        }
    }

    // ---- 3. The judge ----

    static bool Chooses(string entry) { return entry != Quiet && entry != "Lone" && (entry[1] == 'm' || entry[1] == 'o'); }

    LambekQuestions Build(string language, ICollection<string> only)
    {
        LambekQuestions built = new LambekQuestions { Language = language };
        foreach (KeyValuePair<string, Dictionary<string, double>> word in count.OrderBy(x => x.Key, StringComparer.Ordinal))
        {
            double all = total[word.Key] + 1;
            foreach (KeyValuePair<string, double> entry in word.Value.OrderBy(x => x.Key, StringComparer.Ordinal))
            {
                string id = word.Key + "\t" + entry.Key;
                if (Names(word.Key, entry.Key.Substring(1)) || entry.Value < Least) { continue; }
                if (refused.Contains(id) || (only != null && !only.Contains(id))) { continue; }
                // ("fifth" seen as the fifth and as the sixth, because a book is missing from a series: neither)
                if (Chooses(entry.Key))
                {
                    double chosen = word.Value.Where(x => Chooses(x.Key)).Sum(x => x.Value), same = word.Value.Where(x => x.Key.Substring(1) == entry.Key.Substring(1)).Sum(x => x.Value);
                    if (same < 0.8 * chosen) { continue; }
                }
                if (entry.Key == Quiet) { if (entry.Value / all >= Silence) { built.Silent[word.Key] = Math.Log(entry.Value / all); } }
                else if (entry.Value / all >= Share) { built.Add(word.Key, entry.Key, Math.Log(entry.Value / all)); }
            }
            // A word whose meaning is told again by another ("the author who wrote")
            foreach (IGrouping<string, KeyValuePair<string, double>> meaning in word.Value.Where(x => x.Key[0] == 'R' || x.Key[0] == 'L').GroupBy(x => x.Key.Substring(1), StringComparer.Ordinal))
            {
                string id = word.Key + "\t=" + meaning.Key;
                if (refused.Contains(id) || (only != null && !only.Contains(id))) { continue; }
                if (meaning.Key[0] != '+' && meaning.Key[0] != '-') { continue; }
                if (meaning.Sum(x => x.Value) >= Least && meaning.Sum(x => x.Value) / all >= 0.2)
                {
                    if (!built.Echo.ContainsKey(word.Key)) { built.Echo[word.Key] = new HashSet<string>(StringComparer.Ordinal); }
                    built.Echo[word.Key].Add(meaning.Key);
                }
            }
        }
        foreach (KeyValuePair<string, Dictionary<string, double>> seen in with)
        {
            int tab = seen.Key.IndexOf('\t');
            if (At(count, seen.Key.Substring(0, tab), seen.Key.Substring(tab + 1)) >= 5)
            {
                double most = seen.Value.Values.Max();
                built.With[seen.Key] = new HashSet<string>(seen.Value.Where(x => x.Value >= 0.1 * most).Select(x => x.Key), StringComparer.Ordinal);
            }
        }
        foreach (KeyValuePair<string, Dictionary<string, double>> seen in gave)
        {
            int tab = seen.Key.IndexOf('\t');
            double all = At(count, seen.Key.Substring(0, tab), seen.Key.Substring(tab + 1));
            string[] kept = seen.Value.Where(x => x.Value >= 0.1 * all).Select(x => x.Key).ToArray();
            if (all >= 5 && kept.Length > 0) { built.Gives[seen.Key] = new HashSet<string>(kept, StringComparer.Ordinal); }
        }
        foreach (KeyValuePair<string, Dictionary<string, double>> seen in genders) { built.Genders[seen.Key] = new HashSet<string>(seen.Value.Keys, StringComparer.Ordinal); }
        // (nearly always with the word, and more often than with any word)
        foreach (KeyValuePair<string, Dictionary<string, double>> seen in sees)
        {
            double all;
            if (small.Contains(seen.Key) || heavy.Contains(seen.Key) || !total.TryGetValue(seen.Key, out all) || all < 5) { continue; }
            string[] goes = seen.Value.Where(x => x.Value >= 0.85 * all && x.Value / all >= 1.3 * everywhere[x.Key] / reduced).Select(x => x.Key).ToArray();
            if (goes.Length > 0) { built.Sees[seen.Key] = new HashSet<string>(goes, StringComparer.Ordinal); }
        }
        built.Heavy.UnionWith(heavy);
        foreach (string word in small) { if (At(count, word, Quiet) >= Least) { built.Still.Add(word); } }
        foreach (KeyValuePair<string, Dictionary<string, double>> seen in between)
        {
            double all = seen.Value.Values.Sum();
            Dictionary<string, int> kept = seen.Value.Where(x => x.Value >= 2 && x.Value >= 0.1 * all).ToDictionary(x => x.Key, x => (int)x.Value, StringComparer.Ordinal);
            if (kept.Count > 0) { built.Between[seen.Key] = kept; }
        }
        // The words that turn a relation round, then every verb with them
        foreach (KeyValuePair<string, Dictionary<string, int>> back in built.Between)
        {
            int cut = back.Key.IndexOf('\t');
            Dictionary<string, int> forth;
            if (back.Key[cut + 2] != '-' || !built.Between.TryGetValue(back.Key.Substring(0, cut + 2) + "+" + back.Key.Substring(cut + 3), out forth) || !forth.ContainsKey("-")) { continue; }
            foreach (string word in back.Value.Keys) { if (word != "-" && !forth.ContainsKey(word)) { built.Turns.Add(word); } }
        }
        if (built.Turns.Count > 0)
        {
            foreach (KeyValuePair<string, Dictionary<string, int>> forth in built.Between.ToArray())
            {
                int cut = forth.Key.IndexOf('\t');
                if (forth.Key[cut + 2] != '+' || !forth.Value.ContainsKey("-")) { continue; }
                string word = forth.Key.Substring(0, cut), entry = forth.Key[cut + 1] + "-" + forth.Key.Substring(cut + 3);
                Dictionary<string, double> of;
                if (!built.Entries.TryGetValue(word, out of) || !of.ContainsKey(forth.Key.Substring(cut + 1)) || of.ContainsKey(entry) || refused.Contains(word + "\t" + entry)) { continue; }
                built.Add(word, entry, of[forth.Key.Substring(cut + 1)] - 1);
                built.Turned.Add(word + "\t" + entry);
            }
            foreach (string word in built.Turns) { built.Still.Add(word); if (!built.Silent.ContainsKey(word)) { built.Silent[word] = -1; } }
        }
        built.Judging = only == null;
        if (Allowed != null) { built.Whole.UnionWith(Allowed); }
        else if (only == null) { built.AnyOrder = true; }
        else { built.Whole.UnionWith(only.Where(x => x.StartsWith("\t", StringComparison.Ordinal)).Select(x => x.Substring(1))); }
        built.Refused = refused;
        foreach (KeyValuePair<string, string[]> word in Named.OrderBy(x => x.Key, StringComparer.Ordinal))
        {
            foreach (string meaning in word.Value)
            {
                foreach (string side in new[] { "R", "L" })
                {
                    // (tried like the others, and kept only when it gave a right answer: Wikidata calls the place of a death
                    // "killed in", and "who killed X?" asks no place)
                    if (refused.Contains(word.Key + "\t" + side + meaning) || (only != null && !only.Contains(word.Key + "\t" + side + meaning))) { continue; }
                    double all, n = At(count, word.Key, side + meaning);
                    total.TryGetValue(word.Key, out all);
                    built.Add(word.Key, side + meaning, Math.Log((n + 0.3) / (all + 1)));
                }
            }
        }
        foreach (KeyValuePair<string, Dictionary<char, int>> opening in asks.OrderBy(x => x.Key, StringComparer.Ordinal))
        {
            int all = opening.Value.Values.Sum();
            if (all < 8) { continue; }
            Dictionary<string, double> kinds;
            if (wanted.TryGetValue(opening.Key, out kinds) && kinds.Values.Sum() >= 8)
            {
                double known = kinds.Values.Sum();
                built.Asked[opening.Key] = new HashSet<string>(kinds.Where(x => x.Value >= 0.03 * known).Select(x => x.Key), StringComparer.Ordinal);
            }
            built.Openings[opening.Key] = new string(opening.Value.Where(x => x.Value >= 0.1 * all).Select(x => x.Key).OrderBy(x => x).ToArray());
        }
        return built;
    }

    // What a reading rests on: each word at work with its type and meaning, each word that says nothing
    static IEnumerable<string> Rests(LambekQuestions reader, LambekQuestionReading reading)
    {
        foreach (string whole in LambekQuestions.Wholes(reading)) { yield return "\t" + whole; }
        Dictionary<int, string> does = new Dictionary<int, string>();
        foreach (LambekQuestionStep step in reading.Steps) { if (step.Part >= 0) { does[step.Part] = step.Side + step.Meaning; } }
        for (int i = 0; i < reading.Parts.Length; i++)
        {
            LambekQuestionPart part = reading.Parts[i];
            if (part.Key == null) { continue; }
            string entry;
            if (does.TryGetValue(i, out entry)) { yield return part.Key + "\t" + entry; }
            else if (part.Small) { continue; }
            else if (reader.Silent.ContainsKey(part.Key)) { yield return part.Key + "\t" + Quiet; }
            else { foreach (string meaning in reader.Echo[part.Key]) { if (does.Values.Any(x => x.Substring(1) == meaning)) { yield return part.Key + "\t=" + meaning; } } }
        }
    }

    // A word that chooses is right by chance now and then (the first book of a series is its shortest): five times, not three
    static bool Chosen(string id) { int tab = id.IndexOf('\t'); return id[tab + 1] != '=' && Chooses(id.Substring(tab + 1)); }

    bool Sure(string id) { int tab = id.IndexOf('\t'); return tab > 0 && id[tab + 1] != '=' && id[tab + 1] != '0' && Names(id.Substring(0, tab), id.Substring(tab + 2)); }

    public LambekQuestions Learn(string language, IDictionary<string, int> common)
    {
        Weigh();
        Align();
        Reduce(2);
        // A word seen to choose ("premier", which no treebank of French calls a rank) never says nothing
        foreach (KeyValuePair<string, Dictionary<string, double>> word in count)
        {
            double chose = word.Value.Where(x => Chooses(x.Key)).Sum(x => x.Value);
            if (chose >= Least && chose >= 0.1 * total[word.Key]) { heavy.Add(word.Key); }
        }
        foreach (LambekQuestionPart part in examples.SelectMany(x => x.Parts)) { if (part.Key != null && heavy.Contains(part.Key) && !part.Weighs) { part.Weighs = true; part.Rank = !part.Compares; } }
        Reduce(3);
        HashSet<string> only = null;
        LambekQuestions reader = null;
        for (int round = 0; round < 400; round++)
        {
            reader = Build(language, only);
            Dictionary<string, int> good = new Dictionary<string, int>(StringComparer.Ordinal);
            Dictionary<string, int> bad = new Dictionary<string, int>(StringComparer.Ordinal);
            List<string[]> mistakes = new List<string[]>();
            int answers = 0;
            foreach (LambekQuestionExample example in examples)
            {
                LambekQuestionReading reading = reader.Read(world, example.Parts);
                if (reading == null) { continue; }
                answers++;
                if (!example.Same(reading.Answer) && example.Near(world, reading.Answer)) { continue; }
                // (an answer of another type than the question asks, a town to "when was she born?", judges nothing)
                if (example.Type == 'n' && reader.Wants(example.Parts).IndexOf('n') < 0) { continue; }
                string[] rests = Rests(reader, reading).Distinct(StringComparer.Ordinal).ToArray();
                bool right = example.Same(reading.Answer);
                if (!right) { mistakes.Add(rests); }
                foreach (string id in rests) { Dictionary<string, int> of = right ? good : bad; int n; of.TryGetValue(id, out n); of[id] = n + 1; }
            }
            Func<string, int> g = id => { int n; return good.TryGetValue(id, out n) ? n : 0; };
            Func<string, int> b = id => { int n; return bad.TryGetValue(id, out n) ? n : 0; };
            Func<string, double> share = id => b(id) / (double)(g(id) + b(id));
            HashSet<string> blamed = new HashSet<string>(StringComparer.Ordinal);
            foreach (string[] mistake in mistakes)
            {
                string[] of = mistake.Where(id => share(id) > Wrong || (g(id) < 2 && !Sure(id))).ToArray();
                if (of.Length == 0) { continue; }
                double most = of.Max(share);
                foreach (string id in of) { if (share(id) == most) { blamed.Add(id); } }
            }
            // The worst first: what goes with it in the same mistake is judged again without it
            double worst = blamed.Count == 0 ? 0 : blamed.Max(share);
            // (what is put in order before the words that say it: too few albums known is no fault of the word "album")
            if (blamed.Any(id => id[0] == '\t' && share(id) == worst)) { blamed.RemoveWhere(id => id[0] != '\t'); }
            blamed.RemoveWhere(id => share(id) < worst || (share(id) < 1 && good.ContainsKey(id) && g(id) + b(id) < blamed.Where(x => share(x) == worst).Max(x => g(x) + b(x))));
            if (round < 5 || blamed.Count == 0) { Log.Add("judge " + (round + 1) + ": answers " + answers + ", wrong " + mistakes.Count + ", taken out " + blamed.Count); }
            foreach (string id in blamed.Where(x => x[0] == '\t')) { Ordered[id.Substring(1)] = new[] { g(id), b(id) }; }
            if (blamed.Count == 0) { foreach (string id in good.Keys.Concat(bad.Keys).Where(x => x[0] == '\t')) { if (!Ordered.ContainsKey(id.Substring(1))) { Ordered[id.Substring(1)] = new[] { g(id), b(id) }; } } }
            foreach (string id in blamed) { refused.Add(id); }
            // Nothing wrong left to blame: keep what was right often enough, and look again
            // (what may be put in order must be right five times and wrong once in twenty at most)
            HashSet<string> proved = new HashSet<string>(good.Where(x => x.Key[0] == '\t' ? x.Value >= 5 && share(x.Key) <= 0.05 : x.Value >= (Chosen(x.Key) ? 5 : Sure(x.Key) ? 2 : 3) && share(x.Key) <= Wrong).Select(x => x.Key), StringComparer.Ordinal);
            if (blamed.Count > 0) { only = null; continue; }
            if (only != null && only.SetEquals(proved)) { break; }
            only = proved;
        }
        foreach (KeyValuePair<string, int> word in common) { if (word.Value >= 4) { reader.Common[word.Key] = word.Value; } }
        return reader;
    }
}
