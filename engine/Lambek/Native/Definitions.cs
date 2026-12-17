// The definitions of the words of a language, written in that language (for French: the Wiktionnaire), read once from
// <language>.definitions.gz: one line per word and part of speech, "word<TAB>pos<TAB>definition<US>definition...".
// A word is found as the engine writes it: lower case, without accents, apostrophes as spaces
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Text;

public sealed class LambekDefinition
{
    public string Word;
    public string Pos;
    public string[] Senses;
}

public sealed class LambekDefinitions
{
    readonly Dictionary<string, List<LambekDefinition>> words = new Dictionary<string, List<LambekDefinition>>(StringComparer.Ordinal);

    // Where the definitions come from, as the first line says ("#source Wiktionnaire ...")
    public string Source = "";

    public int Count { get { return words.Count; } }

    public static string Key(string text)
    {
        var decomposed = text.Normalize(NormalizationForm.FormD);
        var builder = new StringBuilder(decomposed.Length);
        foreach (var character in decomposed)
        {
            if (CharUnicodeInfo.GetUnicodeCategory(character) != UnicodeCategory.NonSpacingMark) builder.Append(character);
        }
        var result = builder.ToString().Normalize(NormalizationForm.FormC).ToLowerInvariant().Replace("\u00df", "ss");
        builder.Clear();
        var space = false;
        foreach (var character in result)
        {
            var blank = char.IsWhiteSpace(character) || character == '\'' || character == '\u2019' || character == '\u2018' || character == '`';
            if (blank) { space = builder.Length > 0; continue; }
            if (space) { builder.Append(' '); space = false; }
            builder.Append(character);
        }
        return builder.ToString();
    }

    public static LambekDefinitions Load(string path)
    {
        var loaded = new LambekDefinitions();
        using (var stream = File.OpenRead(path))
        using (var zip = new GZipStream(stream, CompressionMode.Decompress))
        using (var reader = new StreamReader(zip, new UTF8Encoding(false)))
        {
            string line;
            while ((line = reader.ReadLine()) != null)
            {
                if (line.StartsWith("#source ", StringComparison.Ordinal)) { loaded.Source = line.Substring(8).Trim(); continue; }
                var parts = line.Split('\t');
                if (parts.Length != 3) continue;
                var key = Key(parts[0]);
                List<LambekDefinition> found;
                if (!loaded.words.TryGetValue(key, out found)) { found = new List<LambekDefinition>(); loaded.words[key] = found; }
                found.Add(new LambekDefinition { Word = parts[0], Pos = parts[1], Senses = parts[2].Split('\u001f') });
            }
        }
        return loaded;
    }

    // The definitions of a word, the word written as it is asked first ("Paris" before "paris" is not told apart here)
    public LambekDefinition[] Find(string word)
    {
        List<LambekDefinition> found;
        return words.TryGetValue(Key(word), out found) ? found.ToArray() : new LambekDefinition[0];
    }
}
