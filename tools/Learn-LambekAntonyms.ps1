#Requires -Version 7.6
<#
.SYNOPSIS
    Lambek learns which adjectives say the contrary of each other ("grand" and "petit"), to read one compared the
    other way round ("Rex est plus petit que Max": Max is more grand than Rex): engine/Lambek/Data/Forms/<language>.antonyms.
    Nothing in it is written by hand.
.DESCRIPTION
    Two sources that do not come from each other must say it, or it is not kept:
      - Wiktionary (CC BY-SA 4.0 and GFDL), as Wiktextract reads it, the English edition: the antonyms of each
        adjective of the language, of the word or of one of its senses, kaikki.org giving a file for each language:
        https://kaikki.org/dictionary/<Language>/kaikki.org-dictionary-<Language>.jsonl
      - the wordnet of the language Lambek reads (engine/Lambek/Data/Dictionaries): the members of the meanings an
        adjective's meanings are the antonym of (WordNet's "!", kept as "anti").
      - for a word its wordnet gives no contrary of, with -English and -Other: the English wordnet (Open English
        WordNet), read through the English word met the most often where the language says the word in the sentences
        of Tatoeba translated from English (CC BY 2.0 FR), among the words the English treebanks tag as adjectives
        ("klein": "small", "groot": "big"; "small" and "big" are contraries in the English wordnet).
    A word and another are each other's contrary when both sources link them (either way round), and each has no
    other contrary both sources give, but for words of the same meaning: "small" is the contrary of "big" and of
    "large", one meaning of the English wordnet. A word of several contraries of different meanings ("old": "young"
    and "new"; "short": "long" and "tall") is left out, as one of them would be wrong where the other is meant.
.EXAMPLE
    ./tools/Learn-LambekAntonyms.ps1 -Language fr -Wiktionary ../kaikki/kaikki.org-dictionary-French.jsonl
#>
param(
    [Parameter(Mandatory)]
    [string] $Language,

    # The file of kaikki.org for the language (JSON lines, one word a line; gzipped or not)
    [Parameter(Mandatory)]
    [string] $Wiktionary,

    # Sentences translated from English (Tatoeba), the English side and the side of the language, one a line, the same
    # line for the same pair: for the words the wordnet of the language gives no contrary of (the Dutch wordnet has no
    # "klein"), the second source is the English wordnet, read through the English word met the most often where the
    # language says the word
    [string] $English,
    [string] $Other,

    [string] $OutFile = (Join-Path $PSScriptRoot "../engine/Lambek/Data/Forms/$Language.antonyms")
)

$ErrorActionPreference = 'Stop'
# (the paths of the translated sentences, kept apart from the words read below)
$englishPath = $English
$otherPath = $Other
$root = Split-Path -Path $PSScriptRoot -Parent
Import-Module (Join-Path $root 'engine/Lambek/Lambek.psd1') -Force
$module = Get-Module Lambek
$plain = { param([string] $text) & $module { param($t) ConvertTo-LambekNormalizedText -Text $t } $text }
$dictionary = & $module { param($l) Get-LambekDictionary -Language $l } $Language
if ($dictionary -isnot [LambekDictionary]) { throw "No wordnet for '$Language' (engine/Lambek/Data/Dictionaries)." }

# What Wiktionary says: each adjective with its antonyms, both ways round, one word each
$said = @{}
# (each word as it is written, with its accents, as the sentences it is met in write it: German "gross" with its sharp s)
$written = @{}
$write = {
    param([string] $plainWord, [string] $form)
    if (-not $written.ContainsKey($plainWord)) { $written[$plainWord] = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal) }
    [void] $written[$plainWord].Add($form.ToLowerInvariant())
}
$link = {
    param([string] $a, [string] $b)
    if (-not $a -or -not $b -or $a -eq $b -or $a -match '[\s_]' -or $b -match '[\s_]') { return }
    if (-not $said.ContainsKey($a)) { $said[$a] = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal) }
    [void] $said[$a].Add($b)
}
$path = [IO.Path]::GetFullPath($Wiktionary)
$stream = [IO.File]::OpenRead($path)
$text = $(if ($path.EndsWith('.gz')) { [IO.Compression.GZipStream]::new($stream, [IO.Compression.CompressionMode]::Decompress) } else { $stream })
$reader = [IO.StreamReader]::new($text, [Text.Encoding]::UTF8)
try {
    while ($null -ne ($line = $reader.ReadLine())) {
        if (-not $line.Contains('"antonyms"') -or -not $line.Contains('"pos": "adj"')) { continue }
        $entry = $line | ConvertFrom-Json -AsHashtable
        if ($entry['pos'] -ne 'adj') { continue }
        $word = & $plain "$($entry['word'])"
        & $write $word "$($entry['word'])"
        $named = [System.Collections.Generic.List[object]]::new()
        if ($entry['antonyms']) { foreach ($one in $entry['antonyms']) { $named.Add($one) } }
        foreach ($sense in @($entry['senses'])) { if ($sense -and $sense['antonyms']) { foreach ($one in $sense['antonyms']) { $named.Add($one) } } }
        foreach ($one in $named) {
            $other = & $plain "$($one['word'])"
            & $write $other "$($one['word'])"
            & $link $word $other
            & $link $other $word
        }
    }
}
finally { $reader.Dispose() }

# What the wordnet says of the same words: for each meaning an adjective meaning is the antonym of, its members
$meanings = {
    param([object] $book, [string] $word, [string] $language)
    $found = [System.Collections.Generic.List[object]]::new()
    foreach ($sense in $book.Senses($word, $language, 'a')) {
        foreach ($to in $book.Links($sense)) {
            if (-not $to.StartsWith('anti:')) { continue }
            $members = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
            foreach ($member in $book.Members($to.Substring(5), $language)) { [void] $members.Add((& $plain $member)) }
            if ($members.Count -gt 0) { $found.Add($members) }
        }
    }
    , $found
}
# (contraries of one meaning: all of them members of one meaning the word is the antonym of)
$oneMeaning = {
    param([object[]] $sets, [string[]] $words)
    foreach ($set in $sets) { if (@($words | Where-Object { -not $set.Contains($_) }).Count -eq 0) { return $true } }
    return $false
}
$both = @{}
# (what each word was read with: the meanings it is the antonym of, and, read through English, the English word of
# each word)
$read = @{}
$lonely = [System.Collections.Generic.List[string]]::new()
foreach ($word in @($said.Keys | Sort-Object)) {
    $sets = & $meanings $dictionary $word $Language
    if ($sets.Count -eq 0) { $lonely.Add($word); continue }
    $agreed = @($said[$word] | Where-Object { $other = $_; @($sets | Where-Object { $_.Contains($other) }).Count -gt 0 } | Sort-Object -Unique)
    if ($agreed.Count -eq 0) { continue }
    $both[$word] = $agreed
    $read[$word] = [pscustomobject]@{ Sets = $sets; English = $null }
}
# The second source through English, for the words the wordnet of the language says nothing of
$through = 0
if ($englishPath -and $otherPath -and $Language -ne 'en' -and $lonely.Count -gt 0) {
    $englishBook = & $module { Get-LambekDictionary -Language 'en' }
    $englishModel = & $module { Get-LambekFormModel -Language 'en' }
    if ($englishBook -is [LambekDictionary] -and $englishModel) {
        $englishSide = [IO.File]::ReadAllLines([IO.Path]::GetFullPath($englishPath))
        $otherSide = [IO.File]::ReadAllLines([IO.Path]::GetFullPath($otherPath))
        [string[]] $adjectives = @($englishModel.Tags.Keys | Where-Object { $_ -ceq $_.ToLowerInvariant() -and @($englishModel.Tags[$_] | Where-Object { "$_".StartsWith('ADJ|') }).Count -gt 0 })
        $needed = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($word in $lonely) {
            foreach ($one in @(@($word) + @($said[$word]))) { if ($written.ContainsKey($one)) { foreach ($form in $written[$one]) { [void] $needed.Add($form) } } }
        }
        $toEnglish = [LambekDialogueWords]::AlignedEach($otherSide, $englishSide, [string[]] @($needed), $adjectives, 20, 12)
        # (the English word of a word: the one its written forms are met with, the same for all of them)
        $inEnglish = {
            param([string] $word)
            if (-not $written.ContainsKey($word)) { return $null }
            $found = @($written[$word] | Where-Object { $toEnglish.ContainsKey($_) } | ForEach-Object { $toEnglish[$_] } | Select-Object -Unique)
            if ($found.Count -ne 1) { return $null }
            return "$($found[0])"
        }
        foreach ($word in $lonely) {
            $mine = & $inEnglish $word
            if (-not $mine) { continue }
            $sets = & $meanings $englishBook $mine 'en'
            if ($sets.Count -eq 0) { continue }
            $agreed = [System.Collections.Generic.List[string]]::new()
            $map = @{}
            foreach ($other in $said[$word]) {
                $yours = & $inEnglish $other
                if (-not $yours -or $yours -eq $mine) { continue }
                if (@($sets | Where-Object { $_.Contains($yours) }).Count -eq 0) { continue }
                $agreed.Add($other)
                $map[$other] = $yours
            }
            if ($agreed.Count -eq 0) { continue }
            $both[$word] = @($agreed | Sort-Object -Unique)
            $read[$word] = [pscustomobject]@{ Sets = $sets; English = $map }
            $through++
        }
    }
}
# Each other's contraries, the two sources agreeing (a link given one way round only counts too), and none of another
# meaning
foreach ($word in @($both.Keys)) {
    foreach ($other in $both[$word]) {
        if (-not $both.ContainsKey($other)) { $both[$other] = @($word) }
        elseif ($word -notin $both[$other]) { $both[$other] = @(@($both[$other]) + $word | Sort-Object -Unique) }
    }
}
# (all of a word's contraries, those given the other way round too, in one meaning of what it was read with: "kurz",
# "weit" by the wordnet and "lang" through English, is left out)
$single = @{}
foreach ($word in @($both.Keys)) {
    $all = @($both[$word])
    if ($all.Count -eq 1) { $single[$word] = $true; continue }
    if (-not $read.ContainsKey($word)) { $single[$word] = $false; continue }
    $how = $read[$word]
    $words = @(foreach ($other in $all) {
            if ($how.English) { if ($how.English.ContainsKey($other)) { $how.English[$other] } else { "?$other" } }
            else { $other }
        })
    $single[$word] = & $oneMeaning $how.Sets ([string[]] @($words | Select-Object -Unique))
}
$pairs = [System.Collections.Generic.SortedSet[string]]::new([StringComparer]::Ordinal)
foreach ($word in $both.Keys) {
    if (-not $single[$word]) { continue }
    foreach ($other in $both[$word]) {
        if (-not $both.ContainsKey($other) -or -not $single[$other] -or $word -notin $both[$other]) { continue }
        $first, $second = @($word, $other) | Sort-Object -CaseSensitive
        # (a pair the wordnet of the language says nothing of, read through English, is marked so: its sources are
        # named for it)
        $native = { param($a, $b) $read.ContainsKey($a) -and -not $read[$a].English -and @($read[$a].Sets | Where-Object { $_.Contains($b) }).Count -gt 0 }
        $mark = $(if ((& $native $first $second) -or (& $native $second $first)) { '' } else { "`tenglish" })
        [void] $pairs.Add("$first`t$second$mark")
    }
}

$named = (& $module { param($l) Get-LambekDictionarySource -Language $l } $Language)
$lines = [System.Collections.Generic.List[string]]::new()
$lines.Add("#lambek-antonyms 1 $Language")
$lines.Add('#source Wiktionary, English edition, by Wiktextract (kaikki.org), CC BY-SA 4.0 and GFDL')
$lines.Add("#source $named")
if ($through -gt 0) { $lines.Add('#english Open English WordNet 2022, through Tatoeba (OPUS v2023-04-12, CC BY 2.0 FR): the pairs marked english') }
foreach ($pair in $pairs) { $lines.Add($pair) }
[IO.File]::WriteAllText([IO.Path]::GetFullPath($OutFile), (($lines -join "`n") + "`n"), [Text.UTF8Encoding]::new($false))
"Written $OutFile"
"  $($pairs.Count) pairs from $($said.Count) adjectives Wiktionary gives antonyms of ($through read through English)"
