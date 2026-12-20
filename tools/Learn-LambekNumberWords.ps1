#Requires -Version 7.6
<#
.SYNOPSIS
    Lambek learns the words that say a number in a language ("deux", "zwanzig", "cento") from the rules of Unicode CLDR,
    never from a list written by hand: engine/Lambek/Data/Forms/<language>.numbers.
.DESCRIPTION
    ICU, the library of Unicode that Windows and .NET carry, writes a number in words by the rules of CLDR (its
    "spellout" rules, Unicode License): every rule set of the language that writes a cardinal ("%spellout-cardinal",
    "%spellout-cardinal-feminine": Portuguese "dois" and "duas"), of the language and of each of its places CLDR writes
    otherwise ("pt_PT" "dezasseis", "fr_BE" "septante"), writes 2 to 20, the tens to 90, 100 and 1000. For 100 and 1000
    the words are the last one written ("one hundred" is "hundred", "eintausend" is "tausend") and the one written before
    another number, not a word of 1 nor one met in 21 ("ciento uno" gives "ciento", not "uno"; "cento e um" gives
    "cento", not "e"); the soft hyphens CLDR puts inside German, Dutch and Italian numbers are taken out.

    A word the treebanks of the language mostly read as another thing than a number is left out: Italian "sei" is
    mostly "you are", so "6" is not read from it. Counts only, in integers.
.EXAMPLE
    ./tools/Learn-LambekNumberWords.ps1 -Language it -Treebank ./ud/it_markit-ud-train.conllu, ./ud/it_twittiro-ud-train.conllu
#>
param(
    [Parameter(Mandatory)]
    [string] $Language,

    # Treebanks of the language (CoNLL-U): how often each word is read as a number (NUM), or as another thing
    [Parameter(Mandatory)]
    [string[]] $Treebank,

    [string] $OutFile = (Join-Path $PSScriptRoot "../engine/Lambek/Data/Forms/$Language.numbers")
)

$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

// The number formats of ICU, as Windows (icu.dll) and Linux (libicui18n.so.N, names ending in _N) give them
public static class LambekIcuNumbers
{
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate IntPtr Open(int style, IntPtr pattern, int length, [MarshalAs(UnmanagedType.LPStr)] string locale, IntPtr parse, ref int status);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int Format(IntPtr format, long number, IntPtr result, int capacity, IntPtr position, ref int status);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int SetText(IntPtr format, int tag, [MarshalAs(UnmanagedType.LPWStr)] string value, int length, ref int status);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int GetText(IntPtr format, int tag, IntPtr result, int capacity, ref int status);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate void Close(IntPtr format);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate void GetVersion(IntPtr version);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int CountLocales();
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate IntPtr GetLocale(int index);

    static IntPtr library;
    static string suffix;

    static T Get<T>(string name)
    {
        IntPtr found;
        if (NativeLibrary.TryGetExport(library, name + suffix, out found) || NativeLibrary.TryGetExport(library, name, out found)) return Marshal.GetDelegateForFunctionPointer<T>(found);
        throw new EntryPointNotFoundException(name);
    }

    static void Load()
    {
        if (library != IntPtr.Zero) return;
        foreach (string name in new[] { "icu.dll", "icuin.dll" }) { if (NativeLibrary.TryLoad(name, out library)) { suffix = ""; return; } }
        for (int version = 99; version >= 50; version--) { if (NativeLibrary.TryLoad("libicui18n.so." + version, out library)) { suffix = "_" + version; return; } }
        throw new DllNotFoundException("ICU was not found.");
    }

    // The version of ICU read ("74.2")
    public static string Version()
    {
        Load();
        IntPtr version = Marshal.AllocHGlobal(4);
        try { Get<GetVersion>("u_getVersion")(version); byte[] parts = new byte[4]; Marshal.Copy(version, parts, 0, 4); return parts[0] + "." + parts[1]; }
        finally { Marshal.FreeHGlobal(version); }
    }

    // The locales ICU knows of a language ("pt", "pt_PT", "fr_BE"...)
    public static string[] Locales(string language)
    {
        Load();
        System.Collections.Generic.List<string> found = new System.Collections.Generic.List<string>();
        int count = Get<CountLocales>("unum_countAvailable")();
        for (int i = 0; i < count; i++)
        {
            string locale = Marshal.PtrToStringAnsi(Get<GetLocale>("unum_getAvailable")(i));
            if (locale == language || locale.StartsWith(language + "_", StringComparison.Ordinal)) found.Add(locale);
        }
        found.Sort(StringComparer.Ordinal);
        return found.ToArray();
    }

    // The public rule sets of the spellout of a language, separated by ";"
    public static string RuleSets(string locale)
    {
        return Use(locale, null, format => Text(format, (IntPtr buffer, int capacity, ref int status) => Get<GetText>("unum_getTextAttribute")(format, 7, buffer, capacity, ref status)));
    }

    // A number in words by a rule set of the language (null: its default)
    public static string Write(long number, string locale, string ruleSet)
    {
        return Use(locale, ruleSet, format => Text(format, (IntPtr buffer, int capacity, ref int status) => Get<Format>("unum_formatInt64")(format, number, buffer, capacity, IntPtr.Zero, ref status)));
    }

    delegate int Fill(IntPtr buffer, int capacity, ref int status);

    static string Text(IntPtr format, Fill fill)
    {
        IntPtr buffer = Marshal.AllocHGlobal(2048);
        try { int status = 0; int length = fill(buffer, 1024, ref status); return status > 0 ? null : Marshal.PtrToStringUni(buffer, length); }
        finally { Marshal.FreeHGlobal(buffer); }
    }

    static string Use(string locale, string ruleSet, Func<IntPtr, string> use)
    {
        Load();
        int status = 0;
        IntPtr format = Get<Open>("unum_open")(5, IntPtr.Zero, 0, locale, IntPtr.Zero, ref status);
        if (status > 0) throw new InvalidOperationException("ICU could not open the spellout of " + locale + " (" + status + ").");
        try
        {
            if (!string.IsNullOrEmpty(ruleSet)) { Get<SetText>("unum_setTextAttribute")(format, 6, ruleSet, ruleSet.Length, ref status); if (status > 0) return null; }
            return use(format);
        }
        finally { Get<Close>("unum_close")(format); }
    }
}
'@

# (how often each word of the treebanks is read as a number, and how often at all)
$numeral = @{}
$seen = @{}
$treebanks = @($Treebank | ForEach-Object { (Resolve-Path -LiteralPath $_).Path })
foreach ($path in $treebanks) {
    foreach ($line in [IO.File]::ReadLines($path)) {
        if ($line.Length -eq 0 -or $line[0] -eq '#') { continue }
        $fields = $line.Split([char] 9)
        if ($fields.Count -lt 4 -or $fields[0] -notmatch '^\d+$') { continue }
        $form = $fields[1].ToLowerInvariant()
        $seen[$form] = 1 + [int] $seen[$form]
        if ($fields[3] -eq 'NUM') { $numeral[$form] = 1 + [int] $numeral[$form] }
    }
}

$values = @(2..20) + @(3..9 | ForEach-Object { 10 * $_ }) + @(100, 1000)
$words = [System.Collections.Generic.SortedDictionary[string, long]]::new([StringComparer]::Ordinal)
$read = [System.Collections.Generic.List[string]]::new()
# (the parts of a number written, cut at its spaces, hyphens and the soft hyphens CLDR puts inside German, Dutch and
# Italian numbers)
$parts = { param([string] $Written) @($Written.ToLowerInvariant() -split '[\s\-\u00AD]+' | Where-Object { $_ }) }
foreach ($locale in [LambekIcuNumbers]::Locales($Language)) {
    $ruleSets = @(([LambekIcuNumbers]::RuleSets($locale) -split ';') | Where-Object { $_ -match '^%spellout-cardinal(-[a-z]+)?$' })
    foreach ($ruleSet in $ruleSets) {
        $read.Add("$locale $ruleSet")
        foreach ($value in $values) {
            $written = [LambekIcuNumbers]::Write($value, $locale, $ruleSet)
            if (-not $written) { continue }
            $said = @()
            if ($value -lt 100) { $said = @($written.Replace([string] [char] 0xAD, '').ToLowerInvariant()) }
            else {
                # (100 and 1000: the word that multiplies, the last one written ("one hundred", "ein-hundert"), and the
                # one written before another number ("ciento uno", "cento e um"): not a word of 1, nor one that joins
                # numbers, met in 21 ("vinte e um", "ein-und-zwanzig"))
                $said = @(@(& $parts $written)[-1])
                $one = @(& $parts ([LambekIcuNumbers]::Write(1, $locale, $ruleSet))) + @(& $parts ([LambekIcuNumbers]::Write(21, $locale, $ruleSet)))
                # (only when that number is written in parts: Dutch "honderdeen" is one word)
                $next = @(& $parts ([LambekIcuNumbers]::Write($value + 1, $locale, $ruleSet)))
                if ($next.Count -gt 1) { $said += @($next | Where-Object { $_ -notin $one }) }
            }
            foreach ($word in $said) { if (-not $words.ContainsKey($word)) { $words[$word] = $value } }
        }
    }
}

$out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutFile)
$writer = [IO.StreamWriter]::new($out, $false, [Text.UTF8Encoding]::new($false))
$writer.NewLine = "`n"
try {
    $writer.WriteLine("# lambek-numbers 1`tICU $([LambekIcuNumbers]::Version()) (Unicode CLDR spellout, Unicode License), rule sets $(@($read | Sort-Object -Unique) -join ', '); read as numbers by $(@($treebanks | ForEach-Object { "$(Split-Path $_ -Leaf) $((Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash.ToLowerInvariant())" }) -join ', ')")
    foreach ($pair in $words.GetEnumerator()) {
        $number = [int] $numeral[$pair.Key]
        $all = [int] $seen[$pair.Key]
        # (a word mostly read as another thing is no number: "sei")
        $kept = $all -eq 0 -or 2 * $number -ge $all
        if ($kept) { $writer.WriteLine("$($pair.Key)`t$($pair.Value)`t$number`t$all") }
        Write-Host ("  {0,-18} {1,5}  {2}/{3}{4}" -f $pair.Key, $pair.Value, $number, $all, $(if ($kept) { '' } else { '  left out' }))
    }
}
finally { $writer.Dispose() }
