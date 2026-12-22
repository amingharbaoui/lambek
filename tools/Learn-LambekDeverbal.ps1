#Requires -Version 7.6
<#
.SYNOPSIS
    Lambek learns which nouns of a language say the act of a verb ("eliminacion" is "eliminar", "Umbenennung" is
    "umbenennen", "deletion" is "delete") from the derivations UniMorph gives, never from a list written by hand:
    engine/Lambek/Data/Forms/<language>.deverbal.gz.
.DESCRIPTION
    UniMorph (CC BY-SA 3.0) gives, for French, English, German, Spanish and Portuguese, the words Wiktionary says are
    made from another one, with their parts of speech ("eliminar  eliminacion  V:N  -cion"). Every noun made from a verb
    is kept with its verb.

    Wiktionary does not say every one ("deletion" comes from Latin, not from "delete"), so the way the language makes
    a noun of a verb is learned from those it says: what the verb loses at its end and what the noun gains after what
    they share ("create", "creation": "e" lost, "ion" gained). A way met with at least a hundredth of the nouns made
    from a verb is applied to every verb of the dictionary of the language (Data/Dictionaries), and the noun it makes
    is kept when the dictionary knows it as a noun ("delete" gives "deletion"). Counts only, in integers.

    Lambek reads the table only to propose a request said with its noun ("the deletion of the files": "delete the
    files?"), never to act on it: the user says yes first.
.EXAMPLE
    ./tools/Learn-LambekDeverbal.ps1 -Language es -Derivations ../unimorph/spa/spa.derivations
#>
param(
    [Parameter(Mandatory)]
    [string] $Language,

    # The derivations of the language in UniMorph (source, derived, parts of speech, affix)
    [Parameter(Mandatory)]
    [string] $Derivations,

    [string] $OutFile = (Join-Path $PSScriptRoot "../engine/Lambek/Data/Forms/$Language.deverbal.gz")
)

$ErrorActionPreference = 'Stop'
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
$path = (Resolve-Path -LiteralPath $Derivations).Path
$made = 0
foreach ($line in [IO.File]::ReadLines($path)) {
    $fields = $line.Split([char] 9)
    if ($fields.Count -lt 3 -or $fields[2] -ne 'V:N') { continue }
    $verb = (& $fold $fields[0]).Trim()
    $noun = (& $fold $fields[1]).Trim()
    if ($verb -notmatch '^\p{L}+$' -or $noun -notmatch '^\p{L}+$' -or $noun -eq $verb) { continue }
    $made++
    if (-not $pairs.ContainsKey($noun)) { $pairs[$noun] = $fields[0].Trim() }
    $shared = 0
    while ($shared -lt [math]::Min($verb.Length, $noun.Length) -and $verb[$shared] -eq $noun[$shared]) { $shared++ }
    if ($shared -lt 3) { continue }
    $way = "$($verb.Substring($shared))>$($noun.Substring($shared))"
    $ways[$way] = 1 + [int] $ways[$way]
}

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
    $writer.WriteLine("# lambek-deverbal 1`t$made nouns of verbs of $(Split-Path $path -Leaf) $((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()), ways $(@($kept | ForEach-Object { "$($_.Key) $($_.Value)" }) -join ', ')")
    foreach ($noun in @($pairs.Keys | Sort-Object { $_ } -Culture ([cultureinfo]::InvariantCulture))) { $writer.WriteLine("$noun`t$($pairs[$noun])") }
}
finally { $writer.Dispose(); $zip.Dispose(); $file.Dispose() }
Write-Host ("  {0}: {1} nouns of verbs ({2} from UniMorph, {3} by the {4} ways learned)" -f $Language, $pairs.Count, ($pairs.Count - $found), $found, $kept.Count)
