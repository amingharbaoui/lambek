// What a first message needs is read from files: the facts, and for each language its model, its dictionary and how often
// each word was written. All of them are begun together, each on its own thread, so the first message waits for the
// longest one only, not for their sum. What is taken here is what the reader of each file gives: nothing is read
// another way, and what was never begun is read as it always was.
using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;

// How often a language wrote each word, the words of its dictionary, bare, and its letters
public sealed class LambekWritten
{
    public LambekFormCounts Counts;
    public HashSet<string> Lexicon;
    public LambekLetters Letters;

    public static LambekWritten Of(LambekForms model, LambekLexicon lexicon)
    {
        HashSet<string> bare = new HashSet<string>(StringComparer.Ordinal);
        if (lexicon != null) { foreach (string form in lexicon.Forms.Keys) { bare.Add(LambekForms.Bare(form)); } }
        return new LambekWritten { Counts = LambekFormCounts.Of(model), Lexicon = bare, Letters = LambekLetters.Of(model) };
    }

    public static LambekWritten Load(string forms, string lexicon) { return Of(LambekForms.Load(forms, false), File.Exists(lexicon) ? LambekLexicon.Load(lexicon) : null); }
}

public static class LambekLoading
{
    static readonly ConcurrentDictionary<string, Task<object>> begun = new ConcurrentDictionary<string, Task<object>>(StringComparer.Ordinal);

    static void Start(string path, string name, Func<object> read) { begun[name + "|" + path] = Task.Run(read); }

    // Begins to read the facts at a path, and the files of each language in a folder (<language>.forms.gz and the others)
    public static void Begin(string facts, string folder, string[] languages)
    {
        if (!string.IsNullOrEmpty(facts) && File.Exists(facts)) { Start(facts, "facts", () => LambekFacts.Load(facts)); }
        foreach (string language in languages)
        {
            string forms = Path.Combine(folder, language + ".forms.gz");
            string lexicon = Path.Combine(folder, language + ".lexicon.gz");
            string learned = Path.Combine(folder, language + ".learned.gz");
            if (!File.Exists(forms)) { continue; }
            // (read once for both: what each word was written, then the model, with what was learned)
            Task<object[]> both = Task.Run(() =>
            {
                LambekForms model = LambekForms.Load(forms);
                LambekLexicon words = File.Exists(lexicon) ? LambekLexicon.Load(lexicon) : null;
                LambekWritten written = LambekWritten.Of(model, words);
                Complete(model, learned, words);
                model.Prepare();
                return new object[] { model, written };
            });
            begun["forms|" + forms] = Task.Run(async () => (await both)[0]);
            begun["written|" + forms] = Task.Run(async () => (await both)[1]);
        }
    }

    // Begins to read how a language sounds
    public static void BeginFluency(string path) { if (File.Exists(path)) { Start(path, "fluency", () => LambekFluency.Load(path)); } }
    public static LambekFluency Fluency(string path) { return Take<LambekFluency>(path, "fluency") ?? LambekFluency.Load(path); }

    // What was begun, once: waited for when it is not read yet. Nothing when it was never begun, or was taken before
    static T Take<T>(string path, string name) where T : class
    {
        Task<object> task;
        return begun.TryRemove(name + "|" + path, out task) ? (T)task.GetAwaiter().GetResult() : null;
    }

    public static LambekFacts Facts(string path) { return Take<LambekFacts>(path, "facts") ?? LambekFacts.Load(path); }

    // The model of a language, with what Lambek learned on its own from plain text and the words of its dictionary, when
    // these were written down
    public static LambekForms Forms(string forms, string learned, string lexicon)
    {
        LambekForms model = Take<LambekForms>(forms, "forms");
        if (model != null) { return model; }
        model = LambekForms.Load(forms);
        Complete(model, learned, File.Exists(lexicon) ? LambekLexicon.Load(lexicon) : null);
        return model;
    }

    static void Complete(LambekForms model, string learned, LambekLexicon words)
    {
        if (File.Exists(learned)) { model.AddLearned(LambekSelfReader.Load(learned)); }
        if (words != null) { model.Lexicon = words; }
    }

    public static LambekWritten Written(string forms, string lexicon) { return Take<LambekWritten>(forms, "written") ?? LambekWritten.Load(forms, lexicon); }
}

// A text as words are compared: no accents, small letters, one space between words, an apostrophe read as a space
public static class LambekPlainText
{
    // (a pronoun joined to its verb stands alone: "deplace-les" is "deplace les")
    static readonly Regex joined = new Regex(@"(?<=\p{L})-(?=(?:les|le|la|lui|leur|moi|toi|nous|vous|en|y|them|it|os|as|o|a|lhes?|los|las|lo)\b)", RegexOptions.IgnoreCase | RegexOptions.Compiled);
    static readonly Regex spaces = new Regex(@"\s+", RegexOptions.IgnoreCase | RegexOptions.Compiled);

    public static string Of(string text)
    {
        // (most words are plain letters: nothing to take off)
        bool simple = true;
        foreach (char c in text) { if (c > 'z' || c < '0' || (c > '9' && c < 'A') || (c > 'Z' && c < 'a')) { simple = false; break; } }
        if (simple) { return text.ToLowerInvariant(); }
        string decomposed = text.Normalize(NormalizationForm.FormD);
        StringBuilder builder = new StringBuilder(decomposed.Length);
        foreach (char c in decomposed)
        {
            if (System.Globalization.CharUnicodeInfo.GetUnicodeCategory(c) != System.Globalization.UnicodeCategory.NonSpacingMark) { builder.Append(c); }
        }
        string result = builder.ToString().Normalize(NormalizationForm.FormC).ToLowerInvariant().Replace("\u00DF", "ss");
        if (result.IndexOf('-') >= 0) { result = joined.Replace(result, " "); }
        result = result.Replace('\'', ' ').Replace('\u2019', ' ').Replace('\u2018', ' ').Replace('`', ' ');
        return spaces.Replace(result, " ").Trim();
    }

    // The forms the model of a language knows, those of its dictionary too, each without its accents
    public static HashSet<string> Forms(LambekForms model)
    {
        HashSet<string> plain = new HashSet<string>(StringComparer.Ordinal);
        if (model.Lexicon != null) { foreach (string form in model.Lexicon.Forms.Keys) { plain.Add(Of(form)); } }
        foreach (string form in model.Tags.Keys) { plain.Add(Of(form)); }
        return plain;
    }
}
