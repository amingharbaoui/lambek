// What Lambek knows of the world: the facts of Wikidata written by tools/Get-LambekFacts.ps1 (Data/Knowledge), read once.
// Each thing has its kinds (a country, a city, a person, a book, a film, a painting, or only a value other facts point
// at), how many Wikipedias have a page on it (the better known first when a name is shared), its names and
// descriptions in French and English, and its facts: a property and a value (another thing, a date with its precision,
// a number with the year it was counted). A name is found in a sentence by its words, without accents or case, the
// longest first. Nothing here guesses: what is not in the file is not known.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.IO;
using System.IO.Compression;
using System.Text;
using System.Threading.Tasks;

public sealed class LambekFact
{
    public string Property;
    // Q90 for a thing, 1802-02-26 for a date (the year negative before our era), 68373433 for a number
    public string Value;
    // The precision of a date (9 the year, 10 the month, 11 the day), the year a number was counted
    public string Extra;
}

public sealed class LambekThing
{
    public string Id;
    public string[] Kinds = new string[0];
    public int Links;
    public readonly Dictionary<string, string> Labels = new Dictionary<string, string>(StringComparer.Ordinal);
    public readonly Dictionary<string, string> Descriptions = new Dictionary<string, string>(StringComparer.Ordinal);
    public readonly List<string> Aliases = new List<string>();
    // The language of each other name, in the same order
    public readonly List<string> AliasLanguages = new List<string>();
    public readonly List<LambekFact> Facts = new List<LambekFact>();

    public bool Is(string kind) { return Array.IndexOf(Kinds, kind) >= 0; }

    // The name in a language, else the name Wikidata gives for every language (mul), else in the other one, else the id
    public string Label(string language)
    {
        string name;
        if (Labels.TryGetValue(language, out name)) { return name; }
        foreach (string other in new[] { "mul", "en", "fr" }) { if (Labels.TryGetValue(other, out name)) { return name; } }
        return Id;
    }

    public string Description(string language)
    {
        string text;
        return Descriptions.TryGetValue(language, out text) ? text : null;
    }

    public LambekFact[] Values(string property)
    {
        List<LambekFact> found = new List<LambekFact>();
        foreach (LambekFact fact in Facts) { if (fact.Property == property) { found.Add(fact); } }
        return found.ToArray();
    }
}

// A name found in a sentence: where it starts among the words, how many words it has, the things it names
public sealed class LambekNameMention
{
    public int Start;
    public int Length;
    public string Name;
    public LambekThing[] Things;
    // Only the last word of a person's name ("Mozart"), said alone
    public bool Surname;
    // Only the first word of a person's name ("Tom"), said alone: a name many people are given
    public bool Given;
}

// Where a phrase was found among the words of a sentence: the place it starts at, how many words it has
public sealed class LambekSpan
{
    public int Start;
    public int Length;
}

public sealed class LambekFacts
{
    public string Source = "";
    public string Endpoint = "";
    public string Day = "";
    public int Count { get { return things.Count; } }

    readonly Dictionary<string, LambekThing> things = new Dictionary<string, LambekThing>(StringComparer.Ordinal);
    readonly Dictionary<string, List<LambekThing>> names = new Dictionary<string, List<LambekThing>>(StringComparer.Ordinal);
    // The names in the other languages (German, Spanish...), each language apart: a question is read with the names of
    // its own language besides those of French, English and every language (mul), never with those of another one
    readonly Dictionary<string, Dictionary<string, List<LambekThing>>> spoken = new Dictionary<string, Dictionary<string, List<LambekThing>>>(StringComparer.Ordinal);
    static readonly HashSet<string> Base = new HashSet<string>(StringComparer.Ordinal) { "fr", "en", "mul" };
    // The language of the question the names are looked for in; none, the names of French, English and mul only
    public string Speaking;
    readonly Dictionary<string, List<LambekThing>> surnames = new Dictionary<string, List<LambekThing>>(StringComparer.Ordinal);
    readonly Dictionary<string, List<LambekThing>> givens = new Dictionary<string, List<LambekThing>>(StringComparer.Ordinal);
    readonly Dictionary<string, List<LambekThing>> pointing = new Dictionary<string, List<LambekThing>>(StringComparer.Ordinal);
    readonly Dictionary<string, List<LambekThing>> kinds = new Dictionary<string, List<LambekThing>>(StringComparer.Ordinal);
    int longest = 1;
    // The names of one word, by their length, made when a name is first looked for one slip away
    Dictionary<int, List<string>> single;

    static string Once(Dictionary<string, string>.AlternateLookup<ReadOnlySpan<char>> pool, ReadOnlySpan<char> text)
    {
        string kept;
        if (pool.TryGetValue(text, out kept)) { return kept; }
        kept = text.ToString();
        pool[text] = kept;
        return kept;
    }

    // Where the first parts of a line lie, cut at its tabs; how many there are
    static int Cut(ReadOnlySpan<char> line, Range[] at)
    {
        int count = 0, from = 0;
        for (int i = 0; i <= line.Length && count < at.Length; i++)
        {
            if (i < line.Length && line[i] != '\t') { continue; }
            at[count++] = new Range(from, i);
            from = i + 1;
        }
        return count;
    }

    public static LambekFacts Load(string path)
    {
        LambekFacts facts = new LambekFacts();
        using (FileStream file = File.OpenRead(path))
        using (GZipStream zip = new GZipStream(file, CompressionMode.Decompress))
        using (StreamReader reader = new StreamReader(zip, new UTF8Encoding(false)))
        {
            string line;
            LambekThing thing = null;
            // (the same short texts again and again: a property, a language, a thing a fact points at, a year; kept
            // once each, a slice of a hundred thousand things fits in a third of the memory)
            Dictionary<string, string> pool = new Dictionary<string, string>(StringComparer.Ordinal);
            Dictionary<string, string>.AlternateLookup<ReadOnlySpan<char>> kept = pool.GetAlternateLookup<ReadOnlySpan<char>>();
            // (the parts of a line are looked for where they lie in it: a copy is made only of one never seen)
            Range[] at = new Range[16];
            while ((line = reader.ReadLine()) != null)
            {
                if (line.Length == 0) { continue; }
                if (line[0] == '#')
                {
                    string[] parts = line.Split('\t');
                    if (parts[0] == "# lambek-facts-1")
                    {
                        if (parts.Length > 1) { facts.Source = parts[1]; }
                        if (parts.Length > 2) { facts.Endpoint = parts[2]; }
                        if (parts.Length > 3) { facts.Day = parts[3]; }
                    }
                    continue;
                }
                ReadOnlySpan<char> text = line.AsSpan();
                int count = Cut(text, at);
                if (count < 3) { continue; }
                ReadOnlySpan<char> id = text[at[1]];
                if (thing == null || !id.SequenceEqual(thing.Id.AsSpan()))
                {
                    string name = id.ToString();
                    if (!facts.things.TryGetValue(name, out thing))
                    {
                        thing = new LambekThing { Id = name };
                        facts.things[thing.Id] = thing;
                    }
                }
                if (at[0].End.Value != 1) { continue; }
                switch (text[0])
                {
                    case 'K':
                        thing.Kinds = text[at[2]].ToString().Split(',').Select(x => Once(kept, x.AsSpan())).ToArray();
                        if (count > 3) { int.TryParse(text[at[3]], NumberStyles.Integer, CultureInfo.InvariantCulture, out thing.Links); }
                        break;
                    case 'L':
                        if (count > 3) { thing.Labels[Once(kept, text[at[2]])] = Once(kept, text[at[3]]); }
                        break;
                    case 'A':
                        if (count > 3) { thing.Aliases.Add(Once(kept, text[at[3]])); thing.AliasLanguages.Add(Once(kept, text[at[2]])); }
                        break;
                    case 'D':
                        if (count > 3) { thing.Descriptions[Once(kept, text[at[2]])] = text[at[3]].ToString(); }
                        break;
                    case 'F':
                        thing.Facts.Add(new LambekFact
                        {
                            Property = Once(kept, text[at[2]]),
                            Value = count > 3 ? (count > 4 && text[at[4]].SequenceEqual("11") ? Once(kept, AsLived(text[at[3]].ToString()).AsSpan()) : Once(kept, text[at[3]])) : "",
                            Extra = count > 4 ? Once(kept, text[at[4]]) : ""
                        });
                        break;
                }
            }
        }
        facts.Index();
        return facts;
    }

    readonly Dictionary<string, bool> mutual = new Dictionary<string, bool>(StringComparer.Ordinal);

    // Whether a relation goes both ways: the brother of someone has them for a brother or a sister, a husband for a wife.
    // Nearly none does, so one in four seen from both ends is enough
    public bool Mutual(string property)
    {
        bool known;
        if (mutual.TryGetValue(property, out known)) { return known; }
        int all = 0, back = 0;
        foreach (LambekThing thing in things.Values)
        {
            foreach (LambekFact fact in thing.Facts)
            {
                LambekThing other;
                if (fact.Property != property || !things.TryGetValue(fact.Value, out other)) { continue; }
                all++;
                if (other.Facts.Any(x => x.Property == property && x.Value == thing.Id)) { back++; }
            }
        }
        known = all > 0 && back * 4 >= all;
        mutual[property] = known;
        return known;
    }

    readonly Dictionary<string, bool> alone = new Dictionary<string, bool>(StringComparer.Ordinal);

    // Whether a relation leads back to one thing: a town is the capital of one country, but many were born there, and the
    // only one known is no answer to "who was born in Crete?"
    public bool LeadsBackToOne(string property)
    {
        bool known;
        if (alone.TryGetValue(property, out known)) { return known; }
        int[] having = pointing.Where(x => x.Key.StartsWith(property + "|", StringComparison.Ordinal)).Select(x => x.Value.Distinct().Count()).ToArray();
        known = having.Length > 0 && having.Count(x => x == 1) * 100 >= having.Length * 97;
        alone[property] = known;
        return known;
    }

    // Wikidata gives every day on the Gregorian calendar, the days before it existed too: Dante would have died on
    // 22 September 1321. A day before 15 October 1582 is said as it was lived, on the Julian calendar (14 September)
    public static string AsLived(string day)
    {
        bool before = day.Length > 0 && day[0] == '-';
        string[] parts = (before ? day.Substring(1) : day).Split('-');
        int y, m, d;
        if (parts.Length != 3 || !int.TryParse(parts[0], out y) || !int.TryParse(parts[1], out m) || !int.TryParse(parts[2], out d)) { return day; }
        if (before) { y = -y; }
        if (y > 1582 || (y == 1582 && (m > 10 || (m == 10 && d >= 15)))) { return day; }
        // The number of the day, from the Gregorian date, then the Julian date of that number
        Func<long, long, long> floor = (a, b) => a >= 0 ? a / b : -((-a + b - 1) / b);
        long shift = (14 - m) / 12, year = y + 4800L - shift, month = m + 12 * shift - 3;
        long number = d + (153 * month + 2) / 5 + 365 * year + floor(year, 4) - floor(year, 100) + floor(year, 400) - 32045;
        long c = number + 32082, e = floor(4 * c + 3, 1461), f = c - floor(1461 * e, 4), g = (5 * f + 2) / 153;
        long day2 = f - (153 * g + 2) / 5 + 1, month2 = g + 3 - 12 * (g / 10), year2 = e - 4800 + g / 10;
        return string.Format(CultureInfo.InvariantCulture, "{0}{1}-{2:00}-{3:00}", year2 < 0 ? "-" : "", Math.Abs(year2), month2, day2);
    }

    // The properties that lead from a thing to another
    public string[] Relations() { return pointing.Keys.Select(x => x.Substring(0, x.IndexOf('|'))).Distinct(StringComparer.Ordinal).OrderBy(x => x, StringComparer.Ordinal).ToArray(); }

    // The names of a thing as they are looked for
    sealed class Ready
    {
        public readonly HashSet<string> Own = new HashSet<string>(StringComparer.Ordinal);
        public readonly Dictionary<string, HashSet<string>> Others = new Dictionary<string, HashSet<string>>(StringComparer.Ordinal);
        public readonly HashSet<string> First = new HashSet<string>(StringComparer.Ordinal);
        public readonly HashSet<string> Last = new HashSet<string>(StringComparer.Ordinal);
    }

    static Ready Prepare(LambekThing thing)
    {
        Ready ready = new Ready();
        foreach (KeyValuePair<string, string> label in thing.Labels) { Own(ready.Own, ready.Others, label.Key, label.Value); }
        for (int a = 0; a < thing.Aliases.Count; a++) { Own(ready.Own, ready.Others, a < thing.AliasLanguages.Count ? thing.AliasLanguages[a] : "mul", thing.Aliases[a]); }
        if (!thing.Is("person")) { return ready; }
        // The first word of a person's name ("Tom" of "Tom Moore") names everyone given that name: kept apart, and
        // an alias that is only that word ("Tom") is no name of that one person. A person is often named by the last
        // word of their name alone ("Mozart", "Einstein")
        foreach (KeyValuePair<string, string> label in thing.Labels)
        {
            if (!Base.Contains(label.Key)) { continue; }
            string[] words = Plain(label.Value).Split(' ');
            if (words.Length > 1 && words[0].Length >= 3) { ready.First.Add(words[0]); }
            if (words.Length > 1 && words[words.Length - 1].Length >= 4) { ready.Last.Add(words[words.Length - 1]); }
        }
        return ready;
    }

    void Index()
    {
        // The names of the things made ready on every core, then put in the index one thing after the other, in order
        // (a block of things at a time: what was made ready is let go before the next block)
        LambekThing[] all = things.Values.ToArray();
        Ready[] names = new Ready[4096];
        for (int at = 0; at < all.Length; at++)
        {
            int place = at % names.Length;
            if (place == 0) { int start = at; Parallel.For(0, Math.Min(names.Length, all.Length - start), i => { names[i] = Prepare(all[start + i]); }); }
            LambekThing thing = all[at];
            HashSet<string> own = names[place].Own;
            Dictionary<string, HashSet<string>> others = names[place].Others;
            HashSet<string> first = names[place].First;
            foreach (string word in first) { Add(givens, word, thing); }
            foreach (string name in own)
            {
                // A name of one or two letters is a word of the sentence, not a name ("a", "us")
                if (name.Length < 3) { continue; }
                if (first.Contains(name)) { continue; }
                Add(this.names, name, thing);
                int words = name.Split(' ').Length;
                if (words > longest) { longest = words; }
            }
            foreach (KeyValuePair<string, HashSet<string>> language in others)
            {
                Dictionary<string, List<LambekThing>> index;
                if (!spoken.TryGetValue(language.Key, out index)) { index = new Dictionary<string, List<LambekThing>>(StringComparer.Ordinal); spoken[language.Key] = index; }
                foreach (string name in language.Value)
                {
                    if (name.Length < 3 || own.Contains(name) || first.Contains(name)) { continue; }
                    Add(index, name, thing);
                    int words = name.Split(' ').Length;
                    if (words > longest) { longest = words; }
                }
            }
            foreach (string word in names[place].Last) { Add(surnames, word, thing); }
            foreach (LambekFact fact in thing.Facts)
            {
                if (fact.Value.Length > 1 && fact.Value[0] == 'Q') { Add(pointing, fact.Property + "|" + fact.Value, thing); }
            }
            // (a thing has each of its kinds once: no need to look for it in the list)
            foreach (string kind in thing.Kinds)
            {
                List<LambekThing> list;
                if (!kinds.TryGetValue(kind, out list)) { list = new List<LambekThing>(); kinds[kind] = list; }
                list.Add(thing);
            }
        }
        // The better known first: the order every answer is read in
        foreach (Dictionary<string, List<LambekThing>> index in new[] { this.names, surnames, givens, pointing, kinds })
        {
            foreach (List<LambekThing> list in index.Values) { list.Sort(Better); }
        }
        foreach (Dictionary<string, List<LambekThing>> index in spoken.Values)
        {
            foreach (List<LambekThing> list in index.Values) { list.Sort(Better); }
        }
    }

    // A name of a thing, kept with the names of French, English and every language, or with those of its own language
    static void Own(HashSet<string> own, Dictionary<string, HashSet<string>> others, string language, string name)
    {
        string plain = Plain(name);
        if (Base.Contains(language)) { own.Add(plain); return; }
        // (a name of a country's own way of the language, "pt-br", is one of the language)
        int dash = language.IndexOf('-');
        if (dash > 0) { language = language.Substring(0, dash); }
        HashSet<string> set;
        if (!others.TryGetValue(language, out set)) { set = new HashSet<string>(StringComparer.Ordinal); others[language] = set; }
        set.Add(plain);
    }

    // The things a name names, in French, English and every language, and in the language of the question
    List<LambekThing> Named(string name)
    {
        List<LambekThing> list;
        names.TryGetValue(name, out list);
        Dictionary<string, List<LambekThing>> index;
        List<LambekThing> more;
        if (Speaking == null || Base.Contains(Speaking) || !spoken.TryGetValue(Speaking, out index) || !index.TryGetValue(name, out more)) { return list; }
        if (list == null) { return more; }
        List<LambekThing> both = new List<LambekThing>(list);
        foreach (LambekThing thing in more) { if (!both.Contains(thing)) { both.Add(thing); } }
        both.Sort(Better);
        return both;
    }

    static int Better(LambekThing a, LambekThing b)
    {
        if (a.Links != b.Links) { return b.Links.CompareTo(a.Links); }
        return string.CompareOrdinal(a.Id, b.Id);
    }

    static void Add(Dictionary<string, List<LambekThing>> index, string key, LambekThing thing)
    {
        List<LambekThing> list;
        if (!index.TryGetValue(key, out list)) { list = new List<LambekThing>(); index[key] = list; }
        // (the things come one after the other: when this one is already in the list, it is the last)
        if (list.Count == 0 || !ReferenceEquals(list[list.Count - 1], thing)) { list.Add(thing); }
    }

    public LambekThing Thing(string id)
    {
        LambekThing thing;
        return id != null && things.TryGetValue(id, out thing) ? thing : null;
    }

    // The things whose property has this value: the books of an author, the country a city is the capital of
    public LambekThing[] Having(string property, string value)
    {
        List<LambekThing> list;
        return pointing.TryGetValue(property + "|" + value, out list) ? list.ToArray() : new LambekThing[0];
    }

    // Every thing of a kind (every country, every city), the better known first
    public LambekThing[] OfKind(string kind)
    {
        List<LambekThing> list;
        return kinds.TryGetValue(kind, out list) ? list.ToArray() : new LambekThing[0];
    }

    // Whether a thing is in a place by one of the paths of facts, each path its properties in order, said with spaces:
    // "P17" (its country), "P17 P30" (the continent of its country). "P17!": every value of that property is the
    // place (a river of France flows in France only)
    public bool Within(LambekThing thing, LambekThing scope, string[] paths)
    {
        if (thing == null || scope == null || paths == null) { return false; }
        foreach (string path in paths)
        {
            if (string.IsNullOrEmpty(path)) { continue; }
            List<LambekThing> here = new List<LambekThing> { thing };
            foreach (string step in path.Split(' '))
            {
                string property = step.TrimEnd('!');
                if (step.EndsWith("!", StringComparison.Ordinal))
                {
                    bool every = true;
                    int count = 0;
                    foreach (LambekThing item in here)
                    {
                        foreach (LambekFact fact in item.Values(property))
                        {
                            count++;
                            if (!string.Equals(fact.Value, scope.Id, StringComparison.OrdinalIgnoreCase)) { every = false; }
                        }
                    }
                    if (count == 0 || !every) { here = new List<LambekThing>(); break; }
                }
                List<LambekThing> next = new List<LambekThing>();
                foreach (LambekThing item in here)
                {
                    foreach (LambekFact fact in item.Values(property))
                    {
                        if (string.Equals(fact.Value, scope.Id, StringComparison.OrdinalIgnoreCase)) { next.Add(scope); continue; }
                        LambekThing value = Thing(fact.Value);
                        if (value != null) { next.Add(value); }
                    }
                }
                here = next;
            }
            foreach (LambekThing item in here) { if (string.Equals(item.Id, scope.Id, StringComparison.OrdinalIgnoreCase)) { return true; } }
        }
        return false;
    }

    // Where one of the phrases is among the words, from a place on: at each place, the longest phrase there (before:
    // the places a phrase may start at end there; to: where every phrase must end). Words are compared without case
    public static LambekSpan[] Spans(string[] words, string[] phrases, int from, int to, int before)
    {
        List<LambekSpan> found = new List<LambekSpan>();
        if (words == null || phrases == null) { return found.ToArray(); }
        List<string[]> split = new List<string[]>();
        foreach (string phrase in phrases) { if (!string.IsNullOrEmpty(phrase)) { split.Add(phrase.Split(' ')); } }
        split.Sort((a, b) => b.Length.CompareTo(a.Length));
        int end = Math.Min(to, before);
        for (int i = Math.Max(from, 0); i < end; i++)
        {
            int longest = 0;
            foreach (string[] parts in split)
            {
                if (parts.Length <= longest) { break; }
                if (i + parts.Length > to || i + parts.Length > words.Length) { continue; }
                bool same = true;
                for (int k = 0; k < parts.Length; k++)
                {
                    if (!string.Equals(words[i + k], parts[k], StringComparison.InvariantCultureIgnoreCase)) { same = false; break; }
                }
                if (same) { longest = parts.Length; }
            }
            if (longest > 0) { found.Add(new LambekSpan { Start = i, Length = longest }); }
        }
        return found.ToArray();
    }

    // Every name in the words of a sentence (already plain), at every place, the longest first at each place
    public LambekNameMention[] Find(string plain)
    {
        List<LambekNameMention> found = new List<LambekNameMention>();
        string[] words = plain.Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries);
        for (int start = 0; start < words.Length; start++)
        {
            for (int length = Math.Min(longest, words.Length - start); length >= 1; length--)
            {
                string name = string.Join(" ", words, start, length);
                List<LambekThing> list = Named(name);
                if (list != null) { found.Add(new LambekNameMention { Start = start, Length = length, Name = name, Things = list.ToArray() }); }
                else if (length == 1 && surnames.TryGetValue(name, out list)) { found.Add(new LambekNameMention { Start = start, Length = 1, Name = name, Things = list.ToArray(), Surname = true }); }
                // (and a first name said alone, beside what else the word names: "Tom" is a river too)
                if (length == 1 && givens.TryGetValue(name, out list)) { found.Add(new LambekNameMention { Start = start, Length = 1, Name = name, Things = list.ToArray(), Given = true }); }
            }
        }
        return found.ToArray();
    }

    // The names of one word one slip from a word (already plain): "frahce" is one slip from "france", "bressil" from
    // "bresil". The better known first (the thing each names that the most pages tell of), then in order
    public LambekNameMention[] Near(string plain)
    {
        if (string.IsNullOrEmpty(plain) || plain.IndexOf(' ') >= 0) { return new LambekNameMention[0]; }
        if (single == null)
        {
            Dictionary<int, List<string>> made = new Dictionary<int, List<string>>();
            foreach (string name in names.Keys)
            {
                if (name.IndexOf(' ') >= 0) { continue; }
                List<string> list;
                if (!made.TryGetValue(name.Length, out list)) { list = new List<string>(); made[name.Length] = list; }
                list.Add(name);
            }
            foreach (List<string> list in made.Values) { list.Sort(string.CompareOrdinal); }
            single = made;
        }
        List<LambekNameMention> found = new List<LambekNameMention>();
        for (int length = plain.Length - 1; length <= plain.Length + 1; length++)
        {
            List<string> list;
            if (!single.TryGetValue(length, out list)) { continue; }
            foreach (string name in list)
            {
                if (LambekDictionary.OneEdit(name, 0, name.Length, plain)) { found.Add(new LambekNameMention { Start = 0, Length = 1, Name = name, Things = names[name].ToArray() }); }
            }
        }
        found.Sort((a, b) =>
        {
            int known = b.Things[0].Links.CompareTo(a.Things[0].Links);
            return known != 0 ? known : string.CompareOrdinal(a.Name, b.Name);
        });
        return found.ToArray();
    }

    // The words of a text as names are compared: no accents, no case, no punctuation, single spaces
    public static string Plain(string text)
    {
        if (string.IsNullOrEmpty(text)) { return ""; }
        // (most names are plain letters: no accent to take off)
        bool simple = true;
        foreach (char c in text) { if (c > '\u007F') { simple = false; break; } }
        if (simple)
        {
            char[] kept = new char[text.Length];
            int n = 0;
            foreach (char c in text)
            {
                if ((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9')) { kept[n++] = c; }
                else if (c >= 'A' && c <= 'Z') { kept[n++] = (char)(c + 32); }
                else if (n > 0 && kept[n - 1] != ' ') { kept[n++] = ' '; }
            }
            while (n > 0 && kept[n - 1] == ' ') { n--; }
            return new string(kept, 0, n);
        }
        string decomposed = text.Normalize(NormalizationForm.FormD);
        StringBuilder builder = new StringBuilder(decomposed.Length);
        bool space = true;
        foreach (char c in decomposed)
        {
            UnicodeCategory category = CharUnicodeInfo.GetUnicodeCategory(c);
            if (category == UnicodeCategory.NonSpacingMark) { continue; }
            if (char.IsLetterOrDigit(c))
            {
                if (c == 'ß') { builder.Append("ss"); }
                else { builder.Append(char.ToLowerInvariant(c)); }
                space = false;
            }
            else if (!space)
            {
                builder.Append(' ');
                space = true;
            }
        }
        return builder.ToString().TrimEnd(' ').Normalize(NormalizationForm.FormC);
    }
}
