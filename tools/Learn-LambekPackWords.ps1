#Requires -Version 7.6
<#
.SYNOPSIS
    Lambek learns the words of a pack in a language the pack was not written in ("servicio" for "service", "parar" for
    "stop"), when two sources agree on them, never from a list written by hand: dsl/<pack>/languages/<language>.json.
.DESCRIPTION
    A pack is written in English and French. A word of another language is given the types of an English word of the
    pack when both of these say it is that word:

    - WordNet (Data/Dictionaries): the word is in a sense the English word and a French word of the pack with the same
      type share ("stop" and "arreter": the sense "come to a halt"), so a sense the pack does not mean is left out;
    - Wiktionary, as Wiktextract reads it (kaikki.org, English edition, CC BY-SA 4.0 and GFDL): the first sense of the
      word, of the same part of speech, is said with that English word ("parar": "to stop").

    One source alone gives what the pack does not mean ("kill" is "borrar" in a sense of WordNet; "joder" in a sense of
    Wiktionary); two agreeing leave few. A word is said in English in Gloss, and is a verb of the actions its English
    word is a verb of. The file is written whole and says where it comes from; one written by hand is never replaced.
.EXAMPLE
    ./tools/Learn-LambekPackWords.ps1 -Pack system -Language es -Wiktionary ../wikt/kaikki.org-dictionary-Spanish.jsonl.gz
#>
param(
    [Parameter(Mandatory)]
    [string] $Pack,

    [Parameter(Mandatory)]
    [string] $Language,

    # The words of the language in Wiktionary, from kaikki.org (kaikki.org-dictionary-<Language>.jsonl.gz)
    [Parameter(Mandatory)]
    [string] $Wiktionary,

    [string] $OutFile = (Join-Path $PSScriptRoot "../dsl/$Pack/languages/$Language.json")
)

$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot '..'
Import-Module (Join-Path $root 'engine/Lambek/Lambek.psd1') -Force
$names = @{ de = 'German'; es = 'Spanish'; it = 'Italian'; nl = 'Dutch'; pt = 'Portuguese' }
if (-not $names.ContainsKey($Language)) { throw "No Wiktionary name for '$Language'." }
$fold = { param([string] $Word) & (Get-Module Lambek) { param($w) ConvertTo-LambekNormalizedText -Text $w } $Word }

$out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutFile)
if (Test-Path -LiteralPath $out) {
    $written = Get-Content -LiteralPath $out -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable
    if (-not $written.ContainsKey('Learned')) { throw "$out was written by hand: it is not replaced." }
}

$data = Get-Content -LiteralPath (Join-Path $root "dsl/$Pack/pack.json") -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable
$english = $data.Words['en']
$french = $data.Words['fr']

# The senses of each word of a dictionary, by part of speech ("v", "n")
function Read-Sense {
    param([string] $Tongue)
    $senses = @{}
    $path = Join-Path $root "engine/Lambek/Data/Dictionaries/$Tongue.dict.gz"
    $stream = [IO.Compression.GZipStream]::new([IO.File]::OpenRead($path), [IO.Compression.CompressionMode]::Decompress)
    $reader = [IO.StreamReader]::new($stream, [Text.Encoding]::UTF8)
    try {
        while ($null -ne ($line = $reader.ReadLine())) {
            if (-not $line.StartsWith("W`t")) { continue }
            $fields = $line.Split([char] 9)
            if ($fields.Count -lt 4 -or $fields[1] -notmatch '^\p{L}+$') { continue }
            $key = "$(& $fold $fields[1])|$($fields[2])"
            if (-not $senses.ContainsKey($key)) { $senses[$key] = [Collections.Generic.HashSet[string]]::new() }
            foreach ($sense in $fields[3].Split(',')) { if ($sense) { [void] $senses[$key].Add($sense) } }
        }
    }
    finally { $reader.Dispose(); $stream.Dispose() }
    return $senses
}
# (a verb of an order takes a thing, "s o^l"; any other word is read as a noun)
$partOf = { param($Types) if (@(@($Types) | Where-Object { "$_" -match '^s ' }).Count -gt 0) { 'v' } else { 'n' } }

$en = Read-Sense -Tongue 'en'
$fr = Read-Sense -Tongue 'fr'
$theirs = Read-Sense -Tongue $Language

# The senses the pack means: shared by an English and a French word of the same type
$meant = @{}
foreach ($word in $english.Keys) {
    $part = & $partOf $english[$word]
    foreach ($other in $french.Keys) {
        if ((& $partOf $french[$other]) -ne $part) { continue }
        if (@(@($english[$word]) | Where-Object { $_ -in @($french[$other]) }).Count -eq 0) { continue }
        $a = $en["$word|$part"]; $b = $fr["$other|$part"]
        if (-not $a -or -not $b) { continue }
        foreach ($sense in $a) {
            if (-not $b.Contains($sense)) { continue }
            if (-not $meant.ContainsKey($word)) { $meant[$word] = [Collections.Generic.HashSet[string]]::new() }
            [void] $meant[$word].Add($sense)
        }
    }
}

# The words of the language in those senses
$candidates = @{}
foreach ($entry in $theirs.GetEnumerator()) {
    $word, $part = $entry.Key.Split('|')
    foreach ($meaning in $meant.Keys) {
        if ((& $partOf $english[$meaning]) -ne $part) { continue }
        foreach ($sense in $entry.Value) {
            if ($meant[$meaning].Contains($sense)) {
                if (-not $candidates.ContainsKey($word)) { $candidates[$word] = [Collections.Generic.HashSet[string]]::new() }
                [void] $candidates[$word].Add($meaning)
                break
            }
        }
    }
}

# Wiktionary: the first sense of the word says it with that English word
$agreed = [ordered]@{}
$name = $names[$Language]
$stream = [IO.Compression.GZipStream]::new([IO.File]::OpenRead((Resolve-Path -LiteralPath $Wiktionary).Path), [IO.Compression.CompressionMode]::Decompress)
$reader = [IO.StreamReader]::new($stream, [Text.Encoding]::UTF8)
try {
    while ($null -ne ($line = $reader.ReadLine())) {
        $head = [regex]::Match($line, '"word": "((?:[^"\\]|\\.)*)", "lang": "' + $name + '"')
        if (-not $head.Success) { continue }
        $word = & $fold ([regex]::Unescape($head.Groups[1].Value))
        if (-not $candidates.ContainsKey($word)) { continue }
        $entry = $line | ConvertFrom-Json
        $part = $(if ($entry.pos -eq 'verb') { 'v' } elseif ($entry.pos -eq 'noun') { 'n' } else { $null })
        if (-not $part) { continue }
        $first = @($entry.senses | Where-Object { $_.glosses -and -not $_.PSObject.Properties['form_of'] -and -not $_.PSObject.Properties['alt_of'] }) | Select-Object -First 1
        if (-not $first) { continue }
        $said = @(($first.glosses[0] -replace '\([^)]*\)', '') -split '[;,]' | ForEach-Object { ($_.Trim().ToLowerInvariant()) -replace '^to ', '' })
        foreach ($meaning in $candidates[$word]) {
            if ((& $partOf $english[$meaning]) -eq $part -and $meaning -in $said) {
                if (-not $agreed.Contains($word)) { $agreed[$word] = $meaning }
            }
        }
    }
}
finally { $reader.Dispose(); $stream.Dispose() }

# The language file: words with the types of their English word, said in English, verbs of the actions
$words = [ordered]@{}
$gloss = [ordered]@{}
foreach ($word in @($agreed.Keys | Sort-Object)) { $words[$word] = @($english[$agreed[$word]]); $gloss[$word] = $agreed[$word] }
$actions = [ordered]@{}
foreach ($action in @($data.Actions)) {
    $verbs = @($agreed.Keys | Where-Object { $agreed[$_] -in @($action.Verbs) } | Sort-Object)
    if ($verbs.Count -gt 0) { $actions[$action.Id] = [ordered]@{ Verbs = $verbs } }
}
$file = [ordered]@{
    Language = $Language
    Learned  = "tools/Learn-LambekPackWords.ps1: words of WordNet in a sense the English and French words of the pack share, whose first sense in Wiktionary ($(Split-Path $Wiktionary -Leaf), SHA-256 $((Get-FileHash -LiteralPath $Wiktionary -Algorithm SHA256).Hash.ToLowerInvariant())) is that English word"
    Words    = $words
    Gloss    = $gloss
    Actions  = $actions
}
New-Item -ItemType Directory -Path (Split-Path $out -Parent) -Force | Out-Null
[IO.File]::WriteAllText($out, (ConvertTo-Json -InputObject $file -Depth 6) + "`n", [Text.UTF8Encoding]::new($false))
Write-Output ("  {0} {1}: {2} words ({3})" -f $Pack, $Language, $words.Count, (@($agreed.Keys | Sort-Object | ForEach-Object { "$_ $($agreed[$_])" }) -join ', '))
