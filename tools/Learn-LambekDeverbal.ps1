#Requires -Version 7.6
<#
.SYNOPSIS
    Lambek learns which nouns of a language say the act of a verb ("eliminacion" is "eliminar", "Umbenennung" is
    "umbenennen", "deletion" is "delete") from the derivations UniMorph gives and the links of WordNet between the
    nouns of acts and their verbs, never from a list written by hand:
    engine/Lambek/Data/Forms/<language>.deverbal.gz.
.DESCRIPTION
    UniMorph (CC BY-SA 3.0) gives, for French, English, German, Spanish and Portuguese, the words Wiktionary says are
    made from another one, with their parts of speech ("eliminar  eliminacion  V:N  -cion"). Every noun made from a verb
    is kept with its verb.

    Princeton WordNet links the nouns of acts and events to the verb they come from ("elimination", "eliminate"), and the
    free wordnets of the other languages give the words of the same meanings ("eliminazione", "eliminare"): a noun and a
    verb of two linked meanings that start the same way are kept too. UniMorph has no derivations for Italian and
    Dutch, that learn from these links alone.

    Neither says every one ("deletion" comes from Latin, not from "delete"), so the way the language makes
    a noun of a verb is learned from those they say: what the verb loses at its end and what the noun gains after what
    they share ("create", "creation": "e" lost, "ion" gained). A way met with at least a hundredth of the nouns made
    from a verb is applied to every verb of the dictionary of the language (Data/Dictionaries), and the noun it makes
    is kept when the dictionary knows it as a noun ("delete" gives "deletion"). Counts only, in integers.

    Lambek reads the table only to propose a request said with its noun ("the deletion of the files": "delete the
    files?"), never to act on it: the user says yes first.
.EXAMPLE
    ./tools/Learn-LambekDeverbal.ps1 -Language es -Derivations ../unimorph/spa/spa.derivations -WordNet ../wordnet -Words ../omw-1.4/mcr/wn-data-spa.tab
.EXAMPLE
    ./tools/Learn-LambekDeverbal.ps1 -Language it -WordNet ../wordnet -Words ../omw-1.4/ita/wn-data-ita.tab
#>
param(
    [Parameter(Mandatory)]
    [string] $Language,

    # The derivations of the language in UniMorph (source, derived, parts of speech, affix)
    [string] $Derivations,

    # Princeton WordNet 3.0 (the folder of data.noun), and the words of the language for its meanings (Open Multilingual
    # Wordnet 1.4, wn-data-<language>.tab)
    [string] $WordNet,
    [string] $Words,

    [string] $OutFile = (Join-Path $PSScriptRoot "../engine/Lambek/Data/Forms/$Language.deverbal.gz")
)

$ErrorActionPreference = 'Stop'
if (-not $Derivations -and -not ($WordNet -and $Words)) { throw 'Give -Derivations, or -WordNet and -Words, or all of them' }
Import-Module (Join-Path $PSScriptRoot '../engine/Lambek/Lambek.psd1') -Force
$fold = { param([string] $Word) & (Get-Module Lambek) { param($w) ConvertTo-LambekNormalizedText -Text $w } $Word }

# The nouns and the verbs the dictionary of the language knows
# (a verb is kept as it is written, to be said back: "loschen" is read, "loeschen" written with its umlaut)
$nouns = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$verbs = [Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)
$dictionary = Join-Path $PSScriptRoot "../engine/Lambek/Data/Dictionaries/$Language.dict.gz"
$stream = [IO.Compression.GZipStream]::new([IO.File]::OpenRead($dictionary), [IO.Compression.CompressionMode]::Decompress)
$reader = [IO.StreamReader]::new($stream, [Text.Encoding]::UTF8)
try {
    while ($null -ne ($line = $reader.ReadLine())) {
        if (-not $line.StartsWith("W`t")) { continue }
        $fields = $line.Split([char] 9)
        if ($fields.Count -lt 3 -or $fields[1] -notmatch '^\p{L}+$') { continue }
        if ($fields[2] -eq 'n') { [void] $nouns.Add((& $fold $fields[1])) }
        elseif ($fields[2] -eq 'v') { $verbs[(& $fold $fields[1])] = $fields[1] }
    }
}
finally { $reader.Dispose(); $stream.Dispose() }

# The nouns UniMorph says are made from a verb, and how
$pairs = [Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)
$ways = @{}
$sources = [Collections.Generic.List[string]]::new()
$made = 0
$shared = {
    param([string] $One, [string] $Other)
    $same = 0
    while ($same -lt [math]::Min($One.Length, $Other.Length) -and $One[$same] -eq $Other[$same]) { $same++ }
    return $same
}
$from = {
    param([string] $Path)
    "$(Split-Path $Path -Leaf) $((Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant())"
}
if ($Derivations) {
    $path = (Resolve-Path -LiteralPath $Derivations).Path
    $sources.Add((& $from $path))
    foreach ($line in [IO.File]::ReadLines($path)) {
        $fields = $line.Split([char] 9)
        if ($fields.Count -lt 3 -or $fields[2] -ne 'V:N') { continue }
        $verb = (& $fold $fields[0]).Trim()
        $noun = (& $fold $fields[1]).Trim()
        if ($verb -notmatch '^\p{L}+$' -or $noun -notmatch '^\p{L}+$' -or $noun -eq $verb) { continue }
        $made++
        if (-not $pairs.ContainsKey($noun)) { $pairs[$noun] = $fields[0].Trim() }
        $same = & $shared $verb $noun
        if ($same -lt 3) { continue }
        $way = "$($verb.Substring($same))>$($noun.Substring($same))"
        $ways[$way] = 1 + [int] $ways[$way]
    }
}
$told = $pairs.Count

# The nouns of acts and events WordNet links to a verb, said in the language: both words known by the dictionary, the
# same at the start for three letters and half the verb. A noun of several verbs is of the one most meanings say, then
# of the one it shares most with
if ($WordNet -and $Words) {
    $book = (Resolve-Path -LiteralPath (Join-Path $WordNet 'data.noun')).Path
    $tab = (Resolve-Path -LiteralPath $Words).Path
    $sources.Add((& $from $book))
    $sources.Add((& $from $tab))
    $lemmas = [Collections.Generic.Dictionary[string, Collections.Generic.List[string]]]::new([StringComparer]::Ordinal)
    foreach ($line in [IO.File]::ReadLines($tab)) {
        $fields = $line.Split([char] 9)
        if ($fields.Count -lt 3 -or $line.StartsWith('#') -or -not $fields[1].EndsWith('lemma') -or $fields[0] -notmatch '-[nv]$') { continue }
        $word = (& $fold $fields[2]).Trim()
        if ($word -notmatch '^\p{L}+$') { continue }
        if (-not $lemmas.ContainsKey($fields[0])) { $lemmas[$fields[0]] = [Collections.Generic.List[string]]::new() }
        if (-not $lemmas[$fields[0]].Contains($word)) { $lemmas[$fields[0]].Add($word) }
    }
    $said = [Collections.Generic.SortedDictionary[string, hashtable]]::new([StringComparer]::Ordinal)
    foreach ($line in [IO.File]::ReadLines($book)) {
        if ($line.StartsWith(' ')) { continue }
        $fields = ($line -split ' \| ', 2)[0].Trim().Split(' ')
        # (the files of the lexicographers of WordNet: 04 is the acts, 11 the events)
        if ($fields[1] -notin '04', '11' -or -not $lemmas.ContainsKey("$($fields[0])-n")) { continue }
        $at = 4 + 2 * [Convert]::ToInt32($fields[3], 16)
        $links = [int] $fields[$at]
        $acts = @(for ($link = 0; $link -lt $links; $link++) {
                $place = $at + 1 + 4 * $link
                if ($fields[$place] -eq '+' -and $fields[$place + 2] -eq 'v') { "$($fields[$place + 1])-v" }
            }) | Select-Object -Unique
        foreach ($act in $acts) {
            if (-not $lemmas.ContainsKey($act)) { continue }
            foreach ($noun in $lemmas["$($fields[0])-n"]) {
                if (-not $nouns.Contains($noun)) { continue }
                foreach ($verb in $lemmas[$act]) {
                    if ($noun -eq $verb -or -not $verbs.ContainsKey($verb)) { continue }
                    $same = & $shared $verb $noun
                    if ($same -lt 3 -or 2 * $same -lt $verb.Length) { continue }
                    if (-not $said.ContainsKey($noun)) { $said[$noun] = @{} }
                    $said[$noun][$verb] = 1 + [int] $said[$noun][$verb]
                }
            }
        }
    }
    foreach ($noun in $said.Keys) {
        if ($pairs.ContainsKey($noun)) { continue }
        $verb = @($said[$noun].Keys | Sort-Object @{ Expression = { $said[$noun][$_] }; Descending = $true }, @{ Expression = { & $shared $_ $noun }; Descending = $true }, @{ Expression = { $_ } })[0]
        $pairs[$noun] = $verbs[$verb]
        $made++
        $same = & $shared $verb $noun
        $way = "$($verb.Substring($same))>$($noun.Substring($same))"
        $ways[$way] = 1 + [int] $ways[$way]
    }
}
$linked = $pairs.Count - $told

# The ways met with at least a hundredth of them, applied to every verb of the dictionary
$kept = @($ways.GetEnumerator() | Where-Object { 100 * $_.Value -ge $made } | Sort-Object @{ Expression = { $_.Value }; Descending = $true }, @{ Expression = { $_.Key } })
$found = 0
foreach ($verb in $verbs.Keys) {
    foreach ($way in $kept) {
        $lost, $gained = $way.Key.Split('>')
        if (-not $verb.EndsWith($lost) -or $verb.Length - $lost.Length -lt 3) { continue }
        $noun = $verb.Substring(0, $verb.Length - $lost.Length) + $gained
        if ($noun -ne $verb -and -not $pairs.ContainsKey($noun) -and $nouns.Contains($noun)) { $pairs[$noun] = $verbs[$verb]; $found++ }
    }
}

$out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutFile)
$file = [IO.File]::Create($out)
$zip = [IO.Compression.GZipStream]::new($file, [IO.Compression.CompressionLevel]::SmallestSize)
$writer = [IO.StreamWriter]::new($zip, [Text.UTF8Encoding]::new($false))
$writer.NewLine = "`n"
try {
    $writer.WriteLine("# lambek-deverbal 1`t$made nouns of verbs of $($sources -join ', '), ways $(@($kept | ForEach-Object { "$($_.Key) $($_.Value)" }) -join ', ')")
    foreach ($noun in @($pairs.Keys | Sort-Object { $_ } -Culture ([cultureinfo]::InvariantCulture))) { $writer.WriteLine("$noun`t$($pairs[$noun])") }
}
finally { $writer.Dispose(); $zip.Dispose(); $file.Dispose() }
Write-Host ("  {0}: {1} nouns of verbs ({2} from UniMorph, {3} from WordNet, {4} by the {5} ways learned)" -f $Language, $pairs.Count, $told, $linked, $found, $kept.Count)
