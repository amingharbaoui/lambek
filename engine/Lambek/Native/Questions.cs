// Questions about the world, read by the grammar: each word has a type and a meaning, the question must reduce to s,
// and the answer is what the meanings give along the reduction. "When did the author who wrote Dune die?":
//
//   when: s t^l    wrote: n n^l (a thing -> its author)    Dune: n    die: n^r t (a thing -> the day it died)
//
// The words "the", "did", "who" have the empty type. Four basic types besides s: n (things), c (how many), t (a day).
// Nothing is written for a language or for a word: LambekQuestionLearner finds the types and the meanings from questions
// and their answers alone, keeps the ones that prove right on others, and writes them (Data/Knowledge/<language>.questions).
//
// A word without a type, a number, a rank or a negation left over, a question that wants a day and gets a person, two
// readings with two answers: nothing is said. The facts are those of Wikidata and those that were told (LambekWorld):
// the reading knows no source.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;

// What is known of the things a question names, whoever said it
public sealed class LambekWorld
{
    sealed class Node
    {
        public readonly Dictionary<string, string[]> Out = new Dictionary<string, string[]>(StringComparer.Ordinal);
        public readonly Dictionary<string, string[]> In = new Dictionary<string, string[]>(StringComparer.Ordinal);
        public readonly Dictionary<string, string[]> Days = new Dictionary<string, string[]>(StringComparer.Ordinal);
        public readonly Dictionary<string, double> Measures = new Dictionary<string, double>(StringComparer.Ordinal);
    }

    readonly LambekFacts facts;
    readonly string[] relations;
    readonly Dictionary<string, Node> nodes = new Dictionary<string, Node>(StringComparer.Ordinal);
    readonly Dictionary<string, Node> told = new Dictionary<string, Node>(StringComparer.Ordinal);
    readonly Dictionary<string, string> toldNames = new Dictionary<string, string>(StringComparer.Ordinal);
    readonly Dictionary<string, string> toldLabels = new Dictionary<string, string>(StringComparer.Ordinal);
    readonly Dictionary<string, string> toldGenders = new Dictionary<string, string>(StringComparer.Ordinal);
    static readonly Node Nothing = new Node();

    public LambekWorld(LambekFacts facts, string[] relations) { this.facts = facts; this.relations = relations; }

    public LambekFacts Facts { get { return facts; } }

    // A thing somebody spoke of, by its name as it was said: its own thing, never the one Wikidata gives that name to
    public string Name(string name)
    {
        string plain = LambekFacts.Plain(name);
        string id;
        if (toldNames.TryGetValue(plain, out id)) { return id; }
        id = "told:" + plain;
        toldNames[plain] = id;
        toldLabels[id] = name;
        told[id] = new Node();
        return id;
    }

    public string ToldThing(string plain) { string id; return toldNames.TryGetValue(plain, out id) ? id : null; }
    // Another conversation: what was told in this one is no longer said
    public void Forget() { told.Clear(); toldNames.Clear(); toldLabels.Clear(); toldGenders.Clear(); }

    public bool AnyTold { get { return toldNames.Count > 0; } }

    static void Put(Dictionary<string, string[]> into, string property, string value)
    {
        string[] old;
        if (!into.TryGetValue(property, out old)) { into[property] = new[] { value }; return; }
        if (Array.IndexOf(old, value) >= 0) { return; }
        into[property] = old.Concat(new[] { value }).OrderBy(x => x, StringComparer.Ordinal).ToArray();
    }

    public void Tell(string thing, string property, string value) { Put(told[thing].Out, property, value); Put(told[value].In, property, thing); }
    public void TellDay(string thing, string property, string day) { Put(told[thing].Days, property, day); }

    Node At(string id)
    {
        Node node;
        if (told.TryGetValue(id, out node)) { return node; }
        if (nodes.TryGetValue(id, out node)) { return node; }
        LambekThing thing = facts == null ? null : facts.Thing(id);
        node = new Node();
        if (thing != null)
        {
            foreach (IGrouping<string, LambekFact> group in thing.Facts.GroupBy(x => x.Property, StringComparer.Ordinal))
            {
                string[] values = group.Select(x => x.Value).Where(x => x.Length > 1 && x[0] == 'Q' && char.IsDigit(x[1])).Distinct(StringComparer.Ordinal).OrderBy(x => x, StringComparer.Ordinal).ToArray();
                if (values.Length > 0) { node.Out[group.Key] = values; }
                // (a day as far as it is known: only the year, the year and the month)
                string[] days = group.Where(x => Day(x.Value)).Select(x => x.Extra == "9" ? Year(x.Value) : x.Extra == "10" ? Month(x.Value) : x.Extra == "11" ? x.Value : null).Where(x => x != null).Distinct(StringComparer.Ordinal).OrderBy(x => x, StringComparer.Ordinal).ToArray();
                if (days.Length > 0) { node.Days[group.Key] = days; }
                double measure;
                if (group.Count() == 1 && double.TryParse(group.First().Value, NumberStyles.Float, CultureInfo.InvariantCulture, out measure)) { node.Measures[group.Key] = measure; }
            }
        }
        if (facts != null)
        {
            foreach (string property in relations)
            {
                LambekThing[] having = facts.Having(property, id);
                if (having.Length > 0) { node.In[property] = having.Select(x => x.Id).OrderBy(x => x, StringComparer.Ordinal).ToArray(); }
            }
        }
        if (thing == null && node.In.Count == 0) { node = Nothing; }
        nodes[id] = node;
        return node;
    }

    static bool Day(string value) { int dash = value.IndexOf('-', 1); return dash > 0 && value.Length - dash == 6; }
    static string Year(string value) { return value.Substring(0, value.IndexOf('-', 1)); }
    static string Month(string value) { return value.Substring(0, value.LastIndexOf('-')); }

    public IEnumerable<KeyValuePair<string, string[]>> Outs(string id) { return At(id).Out.OrderBy(x => x.Key, StringComparer.Ordinal); }
    public IEnumerable<KeyValuePair<string, string[]>> Ins(string id) { return At(id).In.OrderBy(x => x.Key, StringComparer.Ordinal); }
    public IEnumerable<string> DayProperties(string id) { return At(id).Days.Keys.OrderBy(x => x, StringComparer.Ordinal); }

    // The day of a thing: none when it is said to have several of another year, the year alone when only the year is sure
    public string DayOf(string id, string property)
    {
        string[] days;
        if (!At(id).Days.TryGetValue(property, out days)) { return null; }
        if (days.Length == 1) { return days[0]; }
        string[] years = days.Select(YearOf).Distinct(StringComparer.Ordinal).ToArray();
        return years.Length == 1 ? years[0] : null;
    }

    // A length, a height, a number of people: one, or nothing
    public IEnumerable<string> MeasureProperties(string id) { return At(id).Measures.Keys; }
    public double? MeasureOf(string id, string property) { double value; return At(id).Measures.TryGetValue(property, out value) ? value : (double?)null; }

    // What was done with a large set is not done again
    readonly Dictionary<string, LambekMeant> large = new Dictionary<string, LambekMeant>(StringComparer.Ordinal);
    public bool Large(string key, out LambekMeant found) { return large.TryGetValue(key, out found); }
    public void Keep(string key, LambekMeant found) { if (large.Count > 200000) { large.Clear(); } large[key] = found; }

    public static string YearOf(string day) { int dash = day.IndexOf('-', 1); return dash > 0 ? day.Substring(0, dash) : day; }

    // What a relation gives from a thing: "+P50" the authors of a book, "-P50" the books of an author
    public string[] Follow(string id, string relation)
    {
        string[] found;
        Dictionary<string, string[]> side = relation[0] == '+' ? At(id).Out : At(id).In;
        return side.TryGetValue(relation.Substring(1), out found) ? found : new string[0];
    }

    // The gender of a person: what Wikidata says, or what the word that told of them says ("Paul est le frere de Julie")
    public IEnumerable<string> GendersOf(string id)
    {
        string gender;
        if (toldGenders.TryGetValue(id, out gender)) { return new[] { gender }; }
        return Follow(id, "+P21");
    }
    public void TellGender(string thing, string gender) { toldGenders[thing] = gender; }

    public string[] KindsOf(string id)
    {
        LambekThing thing = facts == null ? null : facts.Thing(id);
        return thing == null || thing.Kinds == null ? new string[0] : thing.Kinds;
    }

    public bool Is(string id, string kind)
    {
        LambekThing thing = facts == null ? null : facts.Thing(id);
        return thing != null && thing.Is(kind);
    }

    public string Label(string id, string language)
    {
        string label;
        if (toldLabels.TryGetValue(id, out label)) { return label; }
        LambekThing thing = facts == null ? null : facts.Thing(id);
        return thing == null ? id : thing.Label(language);
    }
}

// What a run of words gives: things (n), how many (c), a day (t)
public sealed class LambekMeant
{
    public char Type;
    public string[] Things;
    public string Said;
    public string Key;
    // The things it was chosen from, in the order it was chosen by ("the largest city": all of them, the largest first)
    public string[] Order;

    public static LambekMeant Of(string[] things)
    {
        string key;
        if (things.Length <= 40) { key = string.Join(",", things); }
        else
        {
            ulong hash = 14695981039346656037UL;
            foreach (string thing in things) { foreach (char c in thing) { hash = (hash ^ c) * 1099511628211UL; } hash = (hash ^ ',') * 1099511628211UL; }
            key = things.Length + "#" + hash.ToString("x");
        }
        return new LambekMeant { Type = 'n', Things = things, Key = "n|" + key };
    }

    public static LambekMeant Of(string[] order, string by)
    {
        LambekMeant one = Of(new[] { order[0] });
        one.Order = order;
        one.Key += "|" + by + "|" + Of(order).Key;
        return one;
    }

    public bool Agrees(LambekMeant other) { return Type == other.Type && Said == other.Said && (Things == null || Things.SequenceEqual(other.Things, StringComparer.Ordinal)); }
    public static LambekMeant Of(char type, string said) { return new LambekMeant { Type = type, Said = said, Key = type + "|" + said }; }
}

// A word or a name of the question, as the grammar takes it
public sealed class LambekQuestionPart
{
    // The word as it is learned: its base form, plain ("wrote" -> "write"); null for a name
    public string Key;
    public string Said;
    // An article, a pronoun, an auxiliary: it may say nothing without having to prove it
    public bool Small;
    // A word of a closed class, a preposition too: it says how things go together, never which relation ("Rihanna's
    // first name" is not her first album because "'s" was seen beside albums)
    public bool Closed;
    public bool Preposition;
    public bool Article;
    // A number, a rank, a superlative, a negation, "and": it never says nothing
    public bool Weighs;
    public bool Rank;
    // "the largest", "more"
    public bool Compares;
    public bool Describes;
    // The word that asks ("when", "in what year"): its type is s x^l, it says nothing of the things
    public bool Asks;
    public bool Joins;
    public bool Negates;
    // The things a name may be, the best known first
    public string[] Things;
}

// One word at work in a reading: its type, its meaning, what it gave
public sealed class LambekQuestionStep
{
    public int Part;
    // Where two things stand side by side
    public int At;
    // R: what it takes is on its right (n n^l); L: on its left (n^r n); J: it joins two (n^r n n^l); T: a name; S: side by side
    public char Side;
    public string Meaning;
    public string Thing;
    public LambekMeant Before;
    public LambekMeant After;
}

public sealed class LambekQuestionReading
{
    public LambekMeant Answer;
    public double Score;
    public LambekQuestionStep[] Steps;
    public LambekQuestionPart[] Parts;
    // The simple types of the words that say something, in order, as LambekChart reduces them; the first word asks
    public string[] Types;
}

public sealed class LambekQuestions
{
    public string Language;
    // word -> side + meaning ("R+P50") -> how sure (a logarithm)
    public readonly Dictionary<string, Dictionary<string, double>> Entries = new Dictionary<string, Dictionary<string, double>>(StringComparer.Ordinal);
    // The words that proved they may say nothing
    public readonly Dictionary<string, double> Silent = new Dictionary<string, double>(StringComparer.Ordinal);
    // A word that may say nothing beside a word of the same meaning ("the author who wrote")
    public readonly Dictionary<string, HashSet<string>> Echo = new Dictionary<string, HashSet<string>>(StringComparer.Ordinal);
    // The words the questions write without a capital, and in how many: such a word alone is no name
    public readonly Dictionary<string, int> Common = new Dictionary<string, int>(StringComparer.Ordinal);
    // The kinds of things it gave ("movie\tL-P179" -> film: never the books of the series)
    public readonly Dictionary<string, HashSet<string>> Gives = new Dictionary<string, HashSet<string>>(StringComparer.Ordinal);
    // The kind of thing a word goes with whatever it does there ("book" -> book): a reading without one leaves out what
    // the word said ("the first Harry Potter book" is no film)
    public readonly Dictionary<string, HashSet<string>> Sees = new Dictionary<string, HashSet<string>>(StringComparer.Ordinal);
    // The genders of the people it gave ("soeur\tR+P3373" -> female): Wikidata has one relation for a brother and a sister
    public readonly Dictionary<string, HashSet<string>> Genders = new Dictionary<string, HashSet<string>>(StringComparer.Ordinal);
    // The words read as a rank, a number or a superlative more often than not: they never say nothing, however one
    // sentence reads them ("la premiere femme")
    public readonly HashSet<string> Heavy = new HashSet<string>(StringComparer.Ordinal);
    // The small words seen to say nothing: "did", "the", never "might"
    public readonly HashSet<string> Still = new HashSet<string>(StringComparer.Ordinal);
    // The small words seen between a word and what it takes ("directed by X": direct R-P57 by; "directed X": nothing)
    public readonly Dictionary<string, Dictionary<string, int>> Between = new Dictionary<string, Dictionary<string, int>>(StringComparer.Ordinal);
    // The small words that turn a relation round: a verb seen as "directed X" (the director of X) and as "directed by
    // X" (what X directed) says that "by" does so for every verb
    public readonly HashSet<string> Turns = new HashSet<string>(StringComparer.Ordinal);
    // The entries made so, that hold only after such a word
    public readonly HashSet<string> Turned = new HashSet<string>(StringComparer.Ordinal);
    // What may be counted or put in order ("-P175>min"): a slice of the world holds the albums of a singer that are
    // known, seldom all the films of a director. Only where the answers proved it
    public readonly HashSet<string> Whole = new HashSet<string>(StringComparer.Ordinal);
    // While it is learned: every small word may say nothing, every order may be made
    public bool Judging;
    public bool AnyOrder;
    public ICollection<string> Refused = new string[0];
    // The kinds of things a meaning of a word was seen with ("publish\tLt:P577" -> book)
    public readonly Dictionary<string, HashSet<string>> With = new Dictionary<string, HashSet<string>>(StringComparer.Ordinal);
    // A way to open a question -> the types its answers have
    public readonly Dictionary<string, string> Openings = new Dictionary<string, string>(StringComparer.Ordinal);
    // And the kinds of things it asks ("who" -> person, band, team)
    public readonly Dictionary<string, HashSet<string>> Asked = new Dictionary<string, HashSet<string>>(StringComparer.Ordinal);

    public const int Longest = 24;
    // The things one name is tried as
    const int Most = 5;
    public int Beam = 40;

    public static LambekQuestions Load(string path, string language)
    {
        LambekQuestions read = new LambekQuestions { Language = language };
        foreach (string line in File.ReadAllLines(path, new UTF8Encoding(false)))
        {
            if (line.Length == 0 || line[0] == '#') { continue; }
            string[] parts = line.Split('\t');
            if (parts.Length < 3) { continue; }
            double sure = parts[0] == "says" ? double.Parse(parts[3], CultureInfo.InvariantCulture) : 1;
            switch (parts[0])
            {
                case "asks":
                    read.Openings[parts[1]] = parts[2];
                    if (parts.Length > 3 && parts[3].Length > 0) { read.Asked[parts[1]] = new HashSet<string>(parts[3].Split(','), StringComparer.Ordinal); }
                    break;
                case "common": read.Common[parts[1]] = int.Parse(parts[2], CultureInfo.InvariantCulture); break;
                case "says": read.Add(parts[1], parts[2], Math.Log(sure)); break;
                case "heavy": read.Heavy.Add(parts[1]); break;
                case "still": read.Still.Add(parts[1]); break;
                case "between": read.Between[parts[1] + "\t" + parts[2]] = parts[3].Split(',').Select(x => x.Split(':')).ToDictionary(x => x[0], x => int.Parse(x[1], CultureInfo.InvariantCulture), StringComparer.Ordinal); break;
                case "turns": read.Turns.Add(parts[1]); break;
                case "turned": read.Turned.Add(parts[1] + "\t" + parts[2]); break;
                case "whole": read.Whole.Add(parts[1]); break;
                case "sees": read.Sees[parts[1]] = new HashSet<string>(parts[2].Split(','), StringComparer.Ordinal); break;
                case "genders": read.Genders[parts[1] + "\t" + parts[2]] = new HashSet<string>(parts[3].Split(','), StringComparer.Ordinal); break;
                case "gives": read.Gives[parts[1] + "\t" + parts[2]] = new HashSet<string>(parts[3].Split(','), StringComparer.Ordinal); break;
                case "with": read.With[parts[1] + "\t" + parts[2]] = new HashSet<string>(parts[3].Split(','), StringComparer.Ordinal); break;
                case "silent": read.Silent[parts[1]] = Math.Log(double.Parse(parts[2], CultureInfo.InvariantCulture)); break;
                case "echo":
                    HashSet<string> with;
                    if (!read.Echo.TryGetValue(parts[1], out with)) { with = new HashSet<string>(StringComparer.Ordinal); read.Echo[parts[1]] = with; }
                    with.Add(parts[2]);
                    break;
            }
        }
        return read;
    }

    // The lines Load reads, in one order
    public string[] Lines()
    {
        Func<double, string> number = x => Math.Exp(x).ToString("0.###", CultureInfo.InvariantCulture);
        List<string> lines = new List<string>();
        foreach (KeyValuePair<string, string> x in Openings.OrderBy(x => x.Key, StringComparer.Ordinal)) { lines.Add("asks\t" + x.Key + "\t" + x.Value + (Asked.ContainsKey(x.Key) ? "\t" + string.Join(",", Asked[x.Key].OrderBy(y => y, StringComparer.Ordinal)) : "")); }
        foreach (KeyValuePair<string, Dictionary<string, double>> word in Entries.OrderBy(x => x.Key, StringComparer.Ordinal))
        {
            foreach (KeyValuePair<string, double> entry in word.Value.OrderBy(x => x.Key, StringComparer.Ordinal)) { lines.Add("says\t" + word.Key + "\t" + entry.Key + "\t" + number(entry.Value)); }
        }
        foreach (KeyValuePair<string, HashSet<string>> x in With.OrderBy(x => x.Key, StringComparer.Ordinal)) { lines.Add("with\t" + x.Key + "\t" + string.Join(",", x.Value.OrderBy(y => y, StringComparer.Ordinal))); }
        foreach (KeyValuePair<string, HashSet<string>> x in Sees.OrderBy(x => x.Key, StringComparer.Ordinal)) { lines.Add("sees\t" + x.Key + "\t" + string.Join(",", x.Value.OrderBy(y => y, StringComparer.Ordinal))); }
        foreach (KeyValuePair<string, HashSet<string>> x in Genders.OrderBy(x => x.Key, StringComparer.Ordinal)) { lines.Add("genders\t" + x.Key + "\t" + string.Join(",", x.Value.OrderBy(y => y, StringComparer.Ordinal))); }
        foreach (KeyValuePair<string, HashSet<string>> x in Gives.OrderBy(x => x.Key, StringComparer.Ordinal)) { lines.Add("gives\t" + x.Key + "\t" + string.Join(",", x.Value.OrderBy(y => y, StringComparer.Ordinal))); }
        foreach (KeyValuePair<string, Dictionary<string, int>> x in Between.OrderBy(x => x.Key, StringComparer.Ordinal)) { lines.Add("between\t" + x.Key + "\t" + string.Join(",", x.Value.OrderBy(y => y.Key, StringComparer.Ordinal).Select(y => y.Key + ":" + y.Value.ToString(CultureInfo.InvariantCulture)))); }
        foreach (string x in Turns.OrderBy(x => x, StringComparer.Ordinal)) { lines.Add("turns\t" + x + "\t"); }
        foreach (string x in Turned.OrderBy(x => x, StringComparer.Ordinal)) { lines.Add("turned\t" + x); }
        foreach (string x in Heavy.OrderBy(x => x, StringComparer.Ordinal)) { lines.Add("heavy\t" + x + "\t"); }
        foreach (string x in Still.OrderBy(x => x, StringComparer.Ordinal)) { lines.Add("still\t" + x + "\t"); }
        foreach (string x in Whole.OrderBy(x => x, StringComparer.Ordinal)) { lines.Add("whole\t" + x + "\t"); }
        foreach (KeyValuePair<string, double> x in Silent.OrderBy(x => x.Key, StringComparer.Ordinal)) { lines.Add("silent\t" + x.Key + "\t" + number(x.Value)); }
        foreach (KeyValuePair<string, HashSet<string>> x in Echo.OrderBy(x => x.Key, StringComparer.Ordinal)) { foreach (string with in x.Value.OrderBy(y => y, StringComparer.Ordinal)) { lines.Add("echo\t" + x.Key + "\t" + with); } }
        foreach (KeyValuePair<string, int> x in Common.OrderBy(x => x.Key, StringComparer.Ordinal)) { lines.Add("common\t" + x.Key + "\t" + x.Value.ToString(CultureInfo.InvariantCulture)); }
        return lines.ToArray();
    }

    public void Add(string word, string entry, double score)
    {
        Dictionary<string, double> of;
        if (!Entries.TryGetValue(word, out of)) { of = new Dictionary<string, double>(StringComparer.Ordinal); Entries[word] = of; }
        of[entry] = score;
    }

    // ---- The words and the names of a question ----

    static bool SmallTag(string upos) { return upos == "DET" || upos == "AUX" || upos == "PRON" || upos == "PART" || upos == "PUNCT" || upos == "INTJ" || upos == "SYM"; }

    // The parts of a question: its names, the longest first, and its other words, read by the forms of the language
    public static LambekQuestionPart[] Split(string text, LambekForms forms, LambekWorld world, IDictionary<string, int> common)
    {
        string[] plain = LambekFacts.Plain(text).Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries);
        string[] raw = Words(text);
        if (plain.Length == 0 || plain.Length != raw.Length || plain.Length > Longest) { return null; }
        LambekFormReading[] read = forms.ReadText(text);

        // The word of the text each word read stands in ("de" and "os" both stand in "dos")
        int[] stands = new int[read.Length], covers = new int[read.Length];
        int at = 0;
        bool inside = false;
        for (int r = 0; r < read.Length; r++)
        {
            string[] own = LambekFacts.Plain(read[r].Form).Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries);
            if (own.Length == 0) { stands[r] = -1; continue; }
            if (inside && at + 1 < plain.Length && own[0] == plain[at + 1]) { at++; inside = false; }
            if (at >= plain.Length) { return null; }
            stands[r] = at;
            covers[r] = own[0] == plain[at] ? Math.Min(own.Length, plain.Length - at) : 1;
            if (own[0] == plain[at]) { at += own.Length; inside = false; }
            else { inside = true; }
        }

        // The names: a capital or a number in it, and more than words every question says
        int[] name = Enumerable.Repeat(-1, plain.Length).ToArray();
        List<string[]> things = new List<string[]>();
        List<int> from = new List<int>();
        LambekNameMention[] mentions = world.Facts == null ? new LambekNameMention[0] : world.Facts.Find(string.Join(" ", plain)).Where(x => !x.Given && !x.Surname).ToArray();
        for (int length = Math.Min(8, plain.Length); length > 0; length--)
        {
            for (int start = 0; start + length <= plain.Length; start++)
            {
                if (Enumerable.Range(start, length).Any(x => name[x] >= 0)) { continue; }
                string said = string.Join(" ", plain, start, length);
                string[] found = null;
                string toldThing = world.ToldThing(said);
                if (toldThing != null) { found = new[] { toldThing }; }
                else
                {
                    if (!Enumerable.Range(start, length).Any(x => char.IsUpper(raw[x][0]) || char.IsDigit(raw[x][0]))) { continue; }
                    int least = Enumerable.Range(start, length).Min(x => { int times; return char.IsDigit(raw[x][0]) ? int.MaxValue : common.TryGetValue(plain[x], out times) ? times : 0; });
                    if (least >= 20 || (length == 1 && (start == 0 || least >= 4))) { continue; }
                    LambekNameMention mention = mentions.FirstOrDefault(x => x.Start == start && x.Length == length);
                    if (mention == null) { continue; }
                    // ("Miami" is a city Lambek only heard of before it is a team called so for short)
                    if (!Labelled(mention.Things[0], said) && mention.Things.Any(x => x.Links == 0 && Labelled(x, said))) { continue; }
                    found = mention.Things.Where(x => x.Links * 4 >= mention.Things[0].Links).Take(Most).Select(x => x.Id).ToArray();
                }
                for (int x = start; x < start + length; x++) { name[x] = things.Count; }
                things.Add(found);
                from.Add(start);
            }
        }

        List<LambekQuestionPart> parts = new List<LambekQuestionPart>();
        HashSet<int> done = new HashSet<int>();
        for (int r = 0; r < read.Length; r++)
        {
            if (stands[r] < 0) { continue; }
            // (a name inside a longer word, "Ramona-Quimby-Reihe": the rest of it is said too)
            if (Enumerable.Range(stands[r], covers[r]).Any(x => name[x] >= 0))
            {
                for (int x = stands[r]; x < stands[r] + covers[r]; x++)
                {
                    int which = name[x];
                    if (which < 0) { parts.Add(new LambekQuestionPart { Key = plain[x], Said = raw[x], Weighs = plain[x].Any(char.IsDigit) }); }
                    else if (done.Add(which)) { parts.Add(new LambekQuestionPart { Things = things[which], Said = string.Join(" ", raw.Where((y, i) => name[i] == which)) }); }
                }
                continue;
            }
            string upos = "" + read[r].Upos;
            string feats = "|" + read[r].Feats + "|";
            string form = LambekFacts.Plain(read[r].Form);
            string key = upos == "VERB" || upos == "NOUN" || upos == "ADJ" || upos == "ADV" || upos == "AUX" ? LambekFacts.Plain("" + read[r].Lemma) : form;
            if (key.Length == 0) { key = form; }
            LambekQuestionPart part = new LambekQuestionPart { Key = key, Said = read[r].Form, Small = SmallTag(upos) };
            part.Rank = feats.Contains("|NumType=Ord|");
            part.Compares = feats.Contains("|Degree=Sup|") || feats.Contains("|Degree=Cmp|");
            part.Negates = feats.Contains("|Polarity=Neg|");
            part.Describes = upos == "ADJ";
            part.Preposition = upos == "ADP";
            part.Closed = part.Small || upos == "ADP" || upos == "SCONJ" || upos == "CCONJ";
            part.Joins = upos == "CCONJ";
            // ("O Justin Bieber nasceu em que ano?": an article asks nothing)
            part.Article = feats.Contains("PronType=Art");
            part.Asks = parts.Count == 0 || feats.Contains("PronType=Int");
            part.Weighs = part.Rank || part.Negates || part.Joins || upos == "NUM" || form.Any(char.IsDigit) || part.Compares;
            if (part.Weighs) { part.Small = false; }
            parts.Add(part);
        }
        return parts.ToArray();
    }

    static bool Labelled(LambekThing thing, string name) { return thing.Labels.Values.Any(x => LambekFacts.Plain(x) == name); }

    // The words of a text as they are written, cut where the plain ones are
    static string[] Words(string text)
    {
        List<string> words = new List<string>();
        StringBuilder word = new StringBuilder();
        foreach (char c in text.Normalize(NormalizationForm.FormC) + " ")
        {
            if (char.IsLetterOrDigit(c)) { word.Append(c); }
            else if (CharUnicodeInfo.GetUnicodeCategory(c) != UnicodeCategory.NonSpacingMark && word.Length > 0) { words.Add(word.ToString()); word.Clear(); }
        }
        return words.ToArray();
    }

    // ---- What a word does with what it takes ----

    // The k-th of a set, by the day its things have ("the second album"), or of a set already in order ("the second
    // largest city"): for the ranks of the language alone
    public static readonly string[] Ranks = { "min2", "min3", "min4", "min5", "min6", "min7", "min8", "min9", "o2", "o3", "o4", "o5", "o6", "o7", "o8", "o9" };
    // Whether a word may have a meaning at all: a rank or a superlative chooses, it is never a relation; a number is no
    // choice; a word that asks or that joins says no relation either
    public static bool Fits(LambekQuestionPart part, string meaning)
    {
        bool choice = meaning[0] == 'm' || meaning[0] == 'o';
        if (meaning == "and") { return part.Joins; }
        if (meaning == "not") { return true; }
        if (part.Rank) { return choice; }
        if (part.Compares) { return choice && !IsRank(meaning); }
        // (what describes a thing chooses it, and leads to no other: "die bevoelkerungsreichste Stadt" is no capital)
        if (part.Describes) { return choice || meaning.StartsWith("k:", StringComparison.Ordinal); }
        if (part.Weighs) { return false; }
        if (part.Asks || part.Closed) { return meaning == "count"; }
        return !IsRank(meaning);
    }

    public static bool IsRank(string meaning) { return Array.IndexOf(Ranks, meaning) >= 0; }

    static double Number(string day)
    {
        bool before = day[0] == '-';
        string[] parts = (before ? day.Substring(1) : day).Split('-');
        double value = int.Parse(parts[0], CultureInfo.InvariantCulture) * 372.0 * (before ? -1 : 1);
        if (parts.Length > 1) { value += 31 * int.Parse(parts[1], CultureInfo.InvariantCulture); }
        if (parts.Length > 2) { value += int.Parse(parts[2], CultureInfo.InvariantCulture); }
        return value;
    }

    static bool Mixed(LambekWorld world, string[] set)
    {
        HashSet<string> shared = null;
        foreach (string id in set)
        {
            string[] own = world.KindsOf(id);
            if (own.Length == 0) { continue; }
            if (shared == null) { shared = new HashSet<string>(own, StringComparer.Ordinal); } else { shared.IntersectWith(own); }
            if (shared.Count == 0) { return true; }
        }
        return false;
    }

    // The things of a set in the order of a day they all have, or of a measure: the first, the last or the k-th of
    // them, or nothing. "min": the first, "max:P1082": the one with the most people, "min3": the third
    static LambekMeant Ranked(LambekWorld world, LambekMeant from, string rank)
    {
        string[] set = from.Things;
        if (rank[0] == 'o')
        {
            int k = rank[1] - '1';
            return from.Order == null || k >= from.Order.Length ? null : LambekMeant.Of(new[] { from.Order[k] });
        }
        if (set.Length < 2 || set.Length > 6000) { return null; }
        string by = rank.Length > 4 ? rank.Substring(4) : null;
        List<KeyValuePair<double, string>> order = new List<KeyValuePair<double, string>>();
        if (by != null)
        {
            // (the few whose measure is not known are the little known ones; more than one in ten, and nothing is said)
            foreach (string id in set) { double? value = world.MeasureOf(id, by); if (value.HasValue) { order.Add(new KeyValuePair<double, string>(value.Value, id)); } }
            if (order.Count * 10 < set.Length * 9) { return null; }
        }
        else
        {
            // (the books and the films of a series are not in one order: "the first movie" is not its first book)
            if (set.Length > 400 || Mixed(world, set)) { return null; }
            int most = 0;
            foreach (IGrouping<string, string> group in set.SelectMany(x => world.DayProperties(x)).GroupBy(x => x, StringComparer.Ordinal).OrderBy(x => x.Key, StringComparer.Ordinal))
            {
                if (group.Count() > most) { most = group.Count(); by = group.Key; }
            }
            // (a thing without its day could be the one asked)
            if (by == null || most < set.Length) { return null; }
            foreach (string id in set)
            {
                string day = world.DayOf(id, by);
                if (day == null) { return null; }
                order.Add(new KeyValuePair<double, string>(Number(day), id));
            }
        }
        if (order.Count < 2) { return null; }
        bool last = rank.StartsWith("max", StringComparison.Ordinal);
        order.Sort((a, b) => { int c = last ? b.Key.CompareTo(a.Key) : a.Key.CompareTo(b.Key); return c != 0 ? c : string.CompareOrdinal(a.Value, b.Value); });
        int at = rank.Length == 4 ? rank[3] - '1' : 0;
        if (at >= order.Count) { return null; }
        // (two on the same day: which is asked is not known)
        if ((at > 0 && order[at - 1].Key == order[at].Key) || (at + 1 < order.Count && order[at + 1].Key == order[at].Key)) { return null; }
        if (at > 0) { return LambekMeant.Of(new[] { order[at].Value }); }
        int clear = 1;
        while (clear < order.Count && clear < 10 && order[clear].Key != order[clear - 1].Key) { clear++; }
        return LambekMeant.Of(order.Take(clear).Select(x => x.Value).ToArray(), rank);
    }

    public static LambekMeant Apply(LambekWorld world, string meaning, LambekMeant to)
    {
        if (to.Type != 'n') { return null; }
        // The first of one thing is that thing ("when did Minecraft first come out?")
        if (meaning == "one") { return to.Things.Length == 1 ? to : null; }
        if (to.Things.Length <= 40) { return Do(world, meaning, to); }
        LambekMeant found;
        string key = meaning + "|" + to.Key;
        if (!world.Large(key, out found)) { found = Do(world, meaning, to); world.Keep(key, found); }
        return found;
    }

    static LambekMeant Do(LambekWorld world, string meaning, LambekMeant to)
    {
        if (meaning == "count") { return LambekMeant.Of('c', to.Things.Length.ToString(CultureInfo.InvariantCulture)); }
        if (meaning.StartsWith("t:", StringComparison.Ordinal))
        {
            string day = to.Things.Length == 1 ? world.DayOf(to.Things[0], meaning.Substring(2)) : null;
            return day == null ? null : LambekMeant.Of('t', day);
        }
        if (meaning.StartsWith("k:", StringComparison.Ordinal))
        {
            string[] kept = to.Things.Where(x => world.Is(x, meaning.Substring(2))).ToArray();
            return kept.Length == 0 ? null : LambekMeant.Of(kept);
        }
        if (meaning[0] == 'm' || meaning[0] == 'o') { return Ranked(world, to, meaning); }
        if (to.Things.Length > 30) { return null; }
        if (to.Things.Length == 1)
        {
            string[] own = world.Follow(to.Things[0], meaning);
            if (Array.IndexOf(own, to.Things[0]) < 0) { return own.Length == 0 ? null : LambekMeant.Of(own); }
        }
        SortedSet<string> all = new SortedSet<string>(StringComparer.Ordinal);
        foreach (string id in to.Things) { foreach (string value in world.Follow(id, meaning)) { if (value != id) { all.Add(value); } } }
        return all.Count == 0 ? null : LambekMeant.Of(all.ToArray());
    }

    static LambekMeant Join(string how, LambekMeant left, LambekMeant right)
    {
        if (left.Type != 'n' || right.Type != 'n') { return null; }
        HashSet<string> other = new HashSet<string>(right.Things, StringComparer.Ordinal);
        string[] both = left.Things.Where(other.Contains).ToArray();
        if (both.Length == 0) { return null; }
        if (how == "and") { return LambekMeant.Of(both); }
        string[] rest = left.Things.Where(x => !other.Contains(x)).ToArray();
        return rest.Length == 0 ? null : LambekMeant.Of(rest);
    }

    // ---- The chart ----

    sealed class Item
    {
        public LambekMeant Meant;
        public double Score;
        public LambekQuestionStep[] Steps;
    }

    static void Put(Dictionary<string, Item> cell, LambekMeant meant, double score, LambekQuestionStep[] left, LambekQuestionStep[] right, LambekQuestionStep step)
    {
        Item old;
        if (cell.TryGetValue(meant.Key, out old) && old.Score >= score) { return; }
        LambekQuestionStep[] steps = new LambekQuestionStep[left.Length + right.Length + (step == null ? 0 : 1)];
        left.CopyTo(steps, 0);
        right.CopyTo(steps, left.Length);
        if (step != null) { steps[steps.Length - 1] = step; }
        cell[meant.Key] = new Item { Meant = meant, Score = score, Steps = steps };
    }

    static readonly LambekQuestionStep[] None = new LambekQuestionStep[0];

    // Every way to read the parts, whole: what each gives, the best way to it
    public LambekQuestionReading[] Chart(LambekWorld world, LambekQuestionPart[] parts, Func<LambekQuestionPart, double?> silent, Func<LambekQuestionPart, IEnumerable<KeyValuePair<string, double>>> entries)
    {
        int n = parts.Length;
        if (n == 0 || n > Longest || !parts.Any(x => x.Things != null)) { return new LambekQuestionReading[0]; }
        Dictionary<string, Item>[,] chart = new Dictionary<string, Item>[n + 1, n + 1];
        double?[] quiet = parts.Select(x => x.Things != null ? null : silent(x)).ToArray();
        KeyValuePair<string, double>[][] words = parts.Select(x => x.Things != null ? new KeyValuePair<string, double>[0] : entries(x).ToArray()).ToArray();
        for (int length = 1; length <= n; length++)
        {
            for (int i = 0; i + length <= n; i++)
            {
                int k = i + length;
                Dictionary<string, Item> cell = new Dictionary<string, Item>(StringComparer.Ordinal);
                chart[i, k] = cell;
                if (length == 1)
                {
                    if (parts[i].Things == null) { continue; }
                    for (int x = 0; x < parts[i].Things.Length; x++)
                    {
                        LambekMeant one = LambekMeant.Of(new[] { parts[i].Things[x] });
                        Put(cell, one, -0.7 * Math.Min(x, 2), None, None, new LambekQuestionStep { Part = i, Side = 'T', Meaning = "", Thing = parts[i].Things[x], After = one });
                    }
                    continue;
                }
                if (quiet[i].HasValue) { foreach (Item item in chart[i + 1, k].Values) { Put(cell, item.Meant, item.Score + quiet[i].Value, item.Steps, None, null); } }
                if (quiet[k - 1].HasValue) { foreach (Item item in chart[i, k - 1].Values) { Put(cell, item.Meant, item.Score + quiet[k - 1].Value, item.Steps, None, null); } }
                foreach (KeyValuePair<string, double> entry in words[i]) { if (entry.Key[0] == 'R') { Take(world, cell, chart[i + 1, k], entry, i); } }
                foreach (KeyValuePair<string, double> entry in words[k - 1]) { if (entry.Key[0] == 'L') { Take(world, cell, chart[i, k - 1], entry, k - 1); } }
                for (int m = i + 1; m < k; m++)
                {
                    if (chart[i, m].Count == 0) { continue; }
                    foreach (Item left in chart[i, m].Values)
                    {
                        if (left.Meant.Type != 'n') { continue; }
                        // Two things side by side: what is both
                        foreach (Item right in chart[m, k].Values) { Both(cell, left, right, "and", -1.0, -1, 'S', m); }
                        if (m + 1 >= k) { continue; }
                        foreach (KeyValuePair<string, double> entry in words[m])
                        {
                            if (entry.Key[0] != 'J') { continue; }
                            foreach (Item right in chart[m + 1, k].Values) { Both(cell, left, right, entry.Key.Substring(1), entry.Value, m, 'J', m); }
                        }
                    }
                }
                if (cell.Count > Beam)
                {
                    foreach (string key in cell.OrderByDescending(x => x.Value.Score).ThenBy(x => x.Key, StringComparer.Ordinal).Skip(Beam).Select(x => x.Key).ToArray()) { cell.Remove(key); }
                }
            }
        }
        return chart[0, n].Values.OrderByDescending(x => x.Score).ThenBy(x => x.Meant.Key, StringComparer.Ordinal).Select(x => new LambekQuestionReading { Answer = x.Meant, Score = x.Score, Steps = x.Steps, Parts = parts }).ToArray();
    }

    static void Take(LambekWorld world, Dictionary<string, Item> cell, Dictionary<string, Item> from, KeyValuePair<string, double> entry, int part)
    {
        string meaning = entry.Key.Substring(1);
        foreach (Item item in from.Values)
        {
            if (item.Steps.Length > 6) { continue; }
            LambekMeant gave = Apply(world, meaning, item.Meant);
            if (gave != null) { Put(cell, gave, item.Score + entry.Value, item.Steps, None, new LambekQuestionStep { Part = part, Side = entry.Key[0], Meaning = meaning, Before = item.Meant, After = gave }); }
        }
    }

    static void Both(Dictionary<string, Item> cell, Item left, Item right, string how, double score, int part, char side, int at)
    {
        if (left.Steps.Length + right.Steps.Length > 7) { return; }
        LambekMeant gave = Join(how, left.Meant, right.Meant);
        if (gave != null) { Put(cell, gave, left.Score + right.Score + score, left.Steps, right.Steps, new LambekQuestionStep { Part = part, At = at, Side = side, Meaning = how, Before = left.Meant, After = gave }); }
    }

    // ---- The strict reading ----

    // What the way a question opens wants for an answer: "n", "c", "t", several, or nothing known
    public string Wants(LambekQuestionPart[] parts)
    {
        foreach (string opening in Opens(parts)) { string types; if (Openings.TryGetValue(opening, out types)) { return types; } }
        return "";
    }

    public static IEnumerable<string> Opens(LambekQuestionPart[] parts)
    {
        if (parts.Length == 0 || parts[0].Key == null) { yield break; }
        if (parts.Length > 1 && parts[1].Key != null) { yield return parts[0].Key + " " + parts[1].Key; }
        yield return parts[0].Key;
    }

    public static HashSet<string> KindsAt(LambekWorld world, LambekQuestionReading reading)
    {
        return new HashSet<string>(reading.Steps.Where(x => x.After.Type == 'n').SelectMany(x => x.After.Things).SelectMany(world.KindsOf).Where(x => x != "value"), StringComparer.Ordinal);
    }

    // Whether a reading holds: the kind of answer the question wants, a relation at work, every name used, every word
    // that says nothing allowed to
    // The choices and the counts of a reading, each with the relations its set comes from
    public static IEnumerable<string> Wholes(LambekQuestionReading reading)
    {
        for (int i = 0; i < reading.Steps.Length; i++)
        {
            LambekQuestionStep step = reading.Steps[i];
            if ((step.Side != 'R' && step.Side != 'L') || step.Meaning == "one") { continue; }
            char first = step.Meaning[0];
            if (step.Meaning != "count" && first != 'm' && first != 'o') { continue; }
            // (a rank of an order already made, "the second largest", rests on what the order rests on)
            string how = step.Meaning == "count" ? "count" : first == 'o' ? "o" : step.Meaning.Substring(0, 3) + (step.Meaning.Length > 4 ? step.Meaning.Substring(3) : "");
            yield return string.Join("&", reading.Steps.Take(i).Where(x => x.Meaning.Length > 1 && (x.Meaning[0] == '+' || x.Meaning[0] == '-')).Select(x => x.Meaning).Distinct(StringComparer.Ordinal).OrderBy(x => x, StringComparer.Ordinal)) + ">" + how;
        }
    }

    public bool Holds(LambekWorld world, LambekQuestionReading reading, Func<LambekQuestionPart, bool> mayBeSilent)
    {
        if (Wants(reading.Parts).IndexOf(reading.Answer.Type) < 0) { return false; }
        // (one thing, or a few that are all asked: never a list the question asks one of)
        if (reading.Answer.Type == 'n' && reading.Answer.Things.Length > 3) { return false; }
        HashSet<int> works = new HashSet<int>(reading.Steps.Where(x => x.Part >= 0).Select(x => x.Part));
        // ("who killed X?" is not answered by a town)
        if (reading.Answer.Type == 'n')
        {
            HashSet<string> wanted = null;
            foreach (string opening in Opens(reading.Parts)) { if (Asked.TryGetValue(opening, out wanted)) { break; } }
            string[] given = reading.Answer.Things.SelectMany(world.KindsOf).Where(x => x != "value").ToArray();
            if (wanted != null && given.Length > 0 && !given.Any(wanted.Contains)) { return false; }
        }
        // (a thing the question names is no answer to it)
        if (reading.Answer.Type == 'n' && reading.Steps.Any(x => x.Side == 'T' && Array.IndexOf(reading.Answer.Things, x.Thing) >= 0)) { return false; }
        HashSet<string> meanings = new HashSet<string>(reading.Steps.Where(x => (x.Side == 'R' || x.Side == 'L') && x.Meaning != "one").Select(x => x.Meaning), StringComparer.Ordinal);
        if (Wholes(reading).Any(x => AnyOrder ? Refused.Contains("\t" + x) : !Whole.Contains(x))) { return false; }
        foreach (LambekQuestionStep step in reading.Steps)
        {
            if (step.Part >= 0 && Turned.Contains(reading.Parts[step.Part].Key + "\t" + step.Side + step.Meaning) && !Turns.Contains(LambekQuestionLearner.Link(reading.Parts, step.Part, step.Side))) { return false; }
        }
        if (meanings.Count == 0) { return false; }
        // (nor who else there is: the one character known of a story, the two films known of a director, are no answer to
        // "who are the characters?". Two such lists together, the first of a series, or what was told, may be)
        LambekQuestionStep end = reading.Steps.LastOrDefault(x => x.Side != 'T' && x.Meaning != "one" && !x.Meaning.StartsWith("k:", StringComparison.Ordinal));
        if (end != null && end.Meaning[0] == '-' && !reading.Steps.Any(x => x.Side == 'T' && x.Thing.StartsWith("told:", StringComparison.Ordinal))) { return false; }
        // (how many there are is never known from those that are known)
        if (meanings.Contains("count")) { return false; }
        HashSet<string> seen = null;
        for (int i = 0; i < reading.Parts.Length; i++)
        {
            LambekQuestionPart part = reading.Parts[i];
            HashSet<string> goes;
            if (part.Key != null && Sees.TryGetValue(part.Key, out goes))
            {
                if (seen == null) { seen = KindsAt(world, reading); }
                if (seen.Count > 0 && !goes.Overlaps(seen)) { return false; }
            }
            if (works.Contains(i)) { continue; }
            if (part.Things != null || part.Weighs || Heavy.Contains(part.Key)) { return false; }
            if (part.Small || mayBeSilent(part)) { continue; }
            HashSet<string> with;
            if (Echo.TryGetValue(part.Key, out with) && with.Any(meanings.Contains)) { continue; }
            return false;
        }
        return true;
    }

    // Whether each word takes and gives things of the kinds it was seen with
    bool Usual(LambekWorld world, LambekQuestionReading reading)
    {
        foreach (LambekQuestionStep step in reading.Steps)
        {
            HashSet<string> kinds;
            if (step.Part >= 0 && step.After.Type == 'n' && (step.Side == 'R' || step.Side == 'L') && Gives.TryGetValue(reading.Parts[step.Part].Key + "\t" + step.Side + step.Meaning, out kinds))
            {
                string[] given = step.After.Things.SelectMany(world.KindsOf).ToArray();
                if (given.Length > 0 && !given.Any(kinds.Contains)) { return false; }
            }
            // (every one of them: a brother is no answer to "who is her sister?")
            if (step.Part >= 0 && step.After.Type == 'n' && (step.Side == 'R' || step.Side == 'L') && Genders.TryGetValue(reading.Parts[step.Part].Key + "\t" + step.Side + step.Meaning, out kinds) && step.After.Things.SelectMany(world.GendersOf).Any(x => !kinds.Contains(x))) { return false; }
            if (step.Part < 0 || step.Before == null || step.Before.Type != 'n' || step.Before.Things.Length > 3 || !With.TryGetValue(reading.Parts[step.Part].Key + "\t" + step.Side + step.Meaning, out kinds)) { continue; }
            string[] own = step.Before.Things.SelectMany(world.KindsOf).ToArray();
            if (own.Length > 0 && !own.Any(kinds.Contains)) { return false; }
        }
        return true;
    }

    // The one reading of a question: null when none holds, or when two hold and do not say the same
    public LambekQuestionReading Read(LambekWorld world, LambekQuestionPart[] parts)
    {
        if (parts == null || parts.Length == 0 || parts[0].Article) { return null; }
        // Of things that were told, a word is read as it is when it tells them (EntriesOf): the few films Lambek knows of a
        // director are no answer to "which film did X direct?", the one that was told is
        bool told = parts.Any(x => x.Things != null) && parts.All(x => x.Things == null || x.Things.All(y => y.StartsWith("told:", StringComparison.Ordinal)));
        LambekQuestionReading[] held = Chart(world, parts,
            x => x.Weighs || Heavy.Contains(x.Key) ? (double?)null : x.Small ? (Judging || Still.Contains(x.Key) ? -0.1 : (double?)null) : Silent.ContainsKey(x.Key) ? Silent[x.Key] : Echo.ContainsKey(x.Key) ? -1.0 : (double?)null,
            x => { Dictionary<string, double> of; if (told) { return EntriesOf(x.Key).Where(y => Fits(x, y.Substring(1))).Select(y => new KeyValuePair<string, double>(y, -1)); } return Entries.TryGetValue(x.Key, out of) ? of.Where(y => Fits(x, y.Key.Substring(1))).OrderBy(y => y.Key, StringComparer.Ordinal) : Enumerable.Empty<KeyValuePair<string, double>>(); })
            .Where(x => Holds(world, x, y => Silent.ContainsKey(y.Key))).ToArray();
        if (held.Length == 0 || held.Any(x => !x.Answer.Agrees(held[0].Answer))) { return null; }
        // (an unusual reading is not said, and is enough to doubt the usual one: "when did Fantastic Beasts come out?" is
        // the film as well as the book)
        if (!held.Any(x => Usual(world, x))) { return null; }
        held[0].Types = TypesOf(held[0]);
        return held[0];
    }

    // ---- What is told ----

    // The names of a sentence somebody says, known or not: its words with a capital, side by side
    static string[] NamesIn(string text, LambekForms forms, IDictionary<string, int> common)
    {
        string[] raw = Words(text);
        List<string> names = new List<string>();
        HashSet<string> known = new HashSet<string>(forms.ReadText(text).Where(x => "" + x.Upos != "PROPN").Select(x => x.Form), StringComparer.Ordinal);
        List<string> run = new List<string>();
        for (int i = 0; i <= raw.Length; i++)
        {
            // (a common noun of German has a capital too: a word its treebanks know, and do not read as a name, is none)
            bool named = i < raw.Length && char.IsUpper(raw[i][0]) && !common.ContainsKey(LambekFacts.Plain(raw[i])) && !(forms.Knows(raw[i]) && known.Contains(raw[i]));
            if (named) { run.Add(raw[i]); continue; }
            if (run.Count > 0) { names.Add(string.Join(" ", run)); run.Clear(); }
        }
        return names.Distinct(StringComparer.Ordinal).ToArray();
    }

    string[] EntriesOf(string word)
    {
        Dictionary<string, double> of;
        string start = word + "\t";
        IEnumerable<string> entries = Between.Where(x => x.Key.StartsWith(start, StringComparison.Ordinal) && x.Value.Values.Sum() >= 3).Select(x => x.Key.Substring(start.Length));
        if (Entries.TryGetValue(word, out of)) { entries = entries.Concat(of.Keys); }
        return entries.Distinct(StringComparer.Ordinal).OrderBy(x => x, StringComparer.Ordinal).ToArray();
    }

    bool Quiet(LambekQuestionPart part, string meaning)
    {
        if (part.Weighs || Heavy.Contains(part.Key)) { return false; }
        if (Silent.ContainsKey(part.Key) || (part.Closed && Still.Contains(part.Key))) { return true; }
        HashSet<string> with;
        return Echo.TryGetValue(part.Key, out with) && with.Contains(meaning);
    }

    // "Zorg wrote Blip": the sentence reduces to s with the same types and the same meanings as "who wrote Blip?", and
    // tells the world that Zorg is what "wrote Blip" gives. "Zorg died in 1990": the same with a day. One fact, or
    // nothing: another word, a negation, two ways to read it that do not say the same, and it is not learned
    public string[] Tell(LambekWorld world, string text, LambekForms forms, string day, string dayWords)
    {
        if (string.IsNullOrEmpty(day)) { day = null; dayWords = null; }
        string sentence = string.IsNullOrEmpty(dayWords) ? text : text.Replace(dayWords, " ");
        string[] names = NamesIn(sentence, forms, Common);
        if (names.Length != (day == null ? 2 : 1)) { return null; }
        LambekWorld scratch = new LambekWorld(null, new string[0]);
        foreach (string name in names) { scratch.Name(name); }
        LambekQuestionPart[] parts = Split(sentence, forms, scratch, Common);
        if (parts == null || parts.Count(x => x.Things != null) != names.Length) { return null; }
        int[] at = Enumerable.Range(0, parts.Length).Where(x => parts[x].Things != null).ToArray();
        // Each way to read it, with how often the word was seen to take a name so
        List<KeyValuePair<string, int>> facts = new List<KeyValuePair<string, int>>();
        Dictionary<string, string> genders = new Dictionary<string, string>(StringComparer.Ordinal);
        for (int w = 0; w < parts.Length; w++)
        {
            if (parts[w].Key == null || parts[w].Weighs || parts[w].Closed) { continue; }
            // (a relation seen three times between a word and a name is what the word says, even where the things known
            // are too few to answer with it: "the films directed by X")
            foreach (string entry in EntriesOf(parts[w].Key))
            {
                string meaning = entry.Substring(1), id = parts[w].Key + "\t" + entry;
                bool isDay = meaning.StartsWith("t:", StringComparison.Ordinal);
                if (isDay != (day != null) || (!isDay && meaning[0] != '+' && meaning[0] != '-')) { continue; }
                // What the word takes: the nearest name on that side, with the small word between seen there before
                // (a day has one name, on either side: "quand est mort Zorg ?", "Zorg est mort en 1990")
                int taken = isDay ? at[0] : entry[0] == 'R' ? at.Where(x => x > w).DefaultIfEmpty(-1).First() : at.Where(x => x < w).DefaultIfEmpty(-1).Last();
                if (taken < 0) { continue; }
                int times = 1;
                if (!isDay)
                {
                    string link = LambekQuestionLearner.Link(parts, w, entry[0]);
                    // ("Moof was written by Splik": who comes after "by" is what the word takes, never the other one)
                    int free = at.First(x => x != taken);
                    if (free > 0 && parts[free - 1].Key != null && Turns.Contains(parts[free - 1].Key) && !Turns.Contains(link)) { continue; }
                    Dictionary<string, int> links;
                    if (Turned.Contains(id)) { if (!Turns.Contains(link)) { continue; } }
                    else if (!Between.TryGetValue(id, out links) || !links.TryGetValue(link, out times)) { continue; }
                }
                // Every other word says nothing there either
                if (Enumerable.Range(0, parts.Length).Any(x => x != w && parts[x].Things == null && !Quiet(parts[x], meaning))) { continue; }
                string thing = parts[taken].Said;
                string made;
                if (isDay) { made = thing + "\t" + meaning.Substring(2) + "\t" + day; }
                else
                {
                    string other = parts[at.First(x => x != taken)].Said;
                    made = meaning[0] == '+' ? thing + "\t" + meaning.Substring(1) + "\t" + other : other + "\t" + meaning.Substring(1) + "\t" + thing;
                    // Who it gives has the gender the word says; a word whose gender was never seen says it is not known
                    HashSet<string> said;
                    string gender = !Genders.TryGetValue(id, out said) ? "?" : said.Count == 1 ? said.First() : null;
                    if (gender != null) { genders[made] = other + "\t" + gender; }
                }
                facts.Add(new KeyValuePair<string, int>(made, times));
            }
        }
        KeyValuePair<string, int>[] ways = facts.GroupBy(x => x.Key, StringComparer.Ordinal).Select(x => new KeyValuePair<string, int>(x.Key, x.Sum(y => y.Value))).OrderByDescending(x => x.Value).ThenBy(x => x.Key, StringComparer.Ordinal).ToArray();
        if (ways.Length == 0 || (ways.Length > 1 && ways[1].Value * 3 > ways[0].Value)) { return null; }
        string[] fact = ways[0].Key.Split('\t');
        string subject = world.Name(fact[0]);
        if (day != null) { world.TellDay(subject, fact[1], day); } else { world.Tell(subject, fact[1], world.Name(fact[2])); }
        string who;
        if (genders.TryGetValue(ways[0].Key, out who)) { world.TellGender(world.Name(who.Split('\t')[0]), who.Split('\t')[1]); }
        return fact;
    }

    // The types of the words at work, in the order of the question, after the word that asks (s x^l)
    public static string[] TypesOf(LambekQuestionReading reading)
    {
        List<string> types = new List<string> { "s", reading.Answer.Type + "^l" };
        Dictionary<int, LambekQuestionStep> of = new Dictionary<int, LambekQuestionStep>();
        foreach (LambekQuestionStep step in reading.Steps) { if (step.Part >= 0) { of[step.Part] = step; } }
        for (int i = 0; i < reading.Parts.Length; i++)
        {
            LambekQuestionStep step;
            // (two things side by side are joined by an "and" that is not said)
            foreach (LambekQuestionStep both in reading.Steps) { if (both.Side == 'S' && both.At == i) { types.Add("n^r"); types.Add("n"); types.Add("n^l"); } }
            if (!of.TryGetValue(i, out step)) { continue; }
            string gives = step.After.Type.ToString();
            switch (step.Side)
            {
                case 'T': types.Add("n"); break;
                case 'R': types.Add(gives); types.Add("n^l"); break;
                case 'L': types.Add("n^r"); types.Add(gives); break;
                case 'J': types.Add("n^r"); types.Add("n"); types.Add("n^l"); break;
            }
        }
        return types.ToArray();
    }
}
