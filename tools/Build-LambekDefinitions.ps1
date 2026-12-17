#Requires -Version 7.6
<#
.SYNOPSIS
    Compiles the definitions of a Wiktionary, written in the language of its words, into engine/Lambek/Data/Dictionaries/<language>.definitions.gz
.DESCRIPTION
    Reads the extraction of a Wiktionary made by wiktextract (https://kaikki.org, one JSON object per line) and keeps,
    for each noun, verb, adjective and adverb the lexicon of the language already knows (its .dict.gz), its first three
    senses. A sense the Wiktionary itself marks as a form of another word, an alternative spelling, obsolete or archaic
    is left out. Nothing is written by hand for a language: the same rules read any Wiktionary.
    The same extraction always gives the same file: the words are sorted, the senses keep the order of the
    dictionary, and gzip writes no date. Licence of the data: CC BY-SA 4.0 (Wiktionary).
.EXAMPLE
    ./tools/Build-LambekDefinitions.ps1 -Extract ./kaikki.org-dictionary-Francais.jsonl -Language fr -Source Wiktionnaire
.NOTES
    French: https://kaikki.org/frwiktionary/Fran%C3%A7ais/ (extraction of fr.wiktionary.org)
#>
param(
    [Parameter(Mandatory)] [string] $Extract,
    [Parameter(Mandatory)] [string] $Language,
    # The name of the dictionary, as the answers say it
    [Parameter(Mandatory)] [string] $Source,
    [string] $Folder = (Join-Path $PSScriptRoot '../engine/Lambek/Data/Dictionaries')
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$parts = @{ noun = 'n'; verb = 'v'; adj = 'a'; adv = 'r' }
$skipped = [System.Collections.Generic.HashSet[string]]::new([string[]] @('form-of', 'alt-of', 'obsolete', 'archaic'))

# The words the lexicon of the language knows: its lemmas (L) and the words of its wordnet (W)
$known = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$stream = [IO.File]::OpenRead((Join-Path $Folder "$Language.dict.gz"))
try {
    $reader = [IO.StreamReader]::new([IO.Compression.GZipStream]::new($stream, [IO.Compression.CompressionMode]::Decompress))
    while ($null -ne ($line = $reader.ReadLine())) {
        if ($line.StartsWith("L`t") -or $line.StartsWith("W`t")) { [void] $known.Add($line.Split("`t")[1].Replace('_', ' ')) }
    }
}
finally { $stream.Dispose() }

$rows = [System.Collections.Generic.List[object]]::new()
$order = 0
foreach ($line in [IO.File]::ReadLines($Extract)) {
    try { $document = [Text.Json.JsonDocument]::Parse($line) } catch { continue }
    try {
        $root = $document.RootElement
        # (an element to write into, as TryGetProperty wants one of its kind)
        $value = [Text.Json.JsonElement]::new()
        if (-not $root.TryGetProperty('pos', [ref] $value) -or -not $parts.ContainsKey($value.GetString())) { continue }
        $part = $parts[$value.GetString()]
        if (-not $root.TryGetProperty('word', [ref] $value)) { continue }
        $word = $value.GetString()
        if (-not $word -or $word.Contains("`t") -or -not $known.Contains($word)) { continue }
        if (-not $root.TryGetProperty('senses', [ref] $value)) { continue }
        $senses = [System.Collections.Generic.List[string]]::new()
        foreach ($sense in $value.EnumerateArray()) {
            $tags = [Text.Json.JsonElement]::new()
            $marked = $false
            if ($sense.TryGetProperty('tags', [ref] $tags)) { foreach ($tag in $tags.EnumerateArray()) { if ($skipped.Contains($tag.GetString())) { $marked = $true } } }
            if ($marked) { continue }
            $glosses = [Text.Json.JsonElement]::new()
            if (-not $sense.TryGetProperty('glosses', [ref] $glosses) -or $glosses.GetArrayLength() -eq 0) { continue }
            # (the last gloss is the sense itself; the ones before it are the senses it belongs to)
            $gloss = $glosses[$glosses.GetArrayLength() - 1].GetString()
            if (-not $gloss) { continue }
            $gloss = ($gloss -replace '\s+', ' ').Trim()
            if ($gloss.Length -lt 3 -or $senses.Contains($gloss)) { continue }
            $senses.Add($gloss)
            if ($senses.Count -eq 3) { break }
        }
        if ($senses.Count -gt 0) { $rows.Add([pscustomobject]@{ Word = $word; Order = $order++; Line = "$word`t$part`t$($senses -join [char] 0x1F)" }) }
    }
    finally { $document.Dispose() }
}

# Sorted by word; one word keeps the order of the dictionary
$sorted = [Linq.Enumerable]::ToList([Linq.Enumerable]::ThenBy([Linq.Enumerable]::OrderBy($rows, [Func[object, string]] { param($row) $row.Word }, [StringComparer]::Ordinal), [Func[object, int]] { param($row) $row.Order }))
$path = Join-Path $Folder "$Language.definitions.gz"
$output = [IO.File]::Create($path)
try {
    $zip = [IO.Compression.GZipStream]::new($output, [IO.Compression.CompressionLevel]::SmallestSize)
    $writer = [IO.StreamWriter]::new($zip, [Text.UTF8Encoding]::new($false))
    $writer.NewLine = "`n"
    $writer.WriteLine("#source $Source")
    foreach ($row in $sorted) { $writer.WriteLine($row.Line) }
    $writer.Dispose()
}
finally { $output.Dispose() }
'{0} definitions of {1} words: {2:N2} MB' -f $sorted.Count, @($sorted | ForEach-Object Word | Select-Object -Unique).Count, ((Get-Item $path).Length / 1MB)
