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

    With -Tldr, a third source adds words: the examples of tldr-pages (CC BY 4.0) that say the same command in English
    and in the language ("Start a container", "Inicia un contenedor"). The word that opens the order in the language is
    the English verb of the pack when at least half of its pages open with that verb in English, on three pages or more,
    and WordNet gives both a sense in common. A noun is kept the same way, when half of the pages of each say the other.
    A verb the dictionary does not have at all is kept as it is said, from five pages ("herstart"). The pages of the
    commands of bench/phrasings.json, and any example with the words of a case of it, are never read.

    One source alone gives what the pack does not mean ("kill" is "borrar" in a sense of WordNet; "joder" in a sense of
    Wiktionary); two agreeing leave few. A word is said in English in Gloss, and is a verb of the actions its English
    word is a verb of. A value the pack reads after a noun ("the service nginx") is read after the word of the language for
    that noun too ("el servicio nginx").

    With -Treebank, the sentences of the pack made of a verb, an article and a noun ("stop the service", "Stop a
    service", "Which service?") are said in the language too: the verb and the noun are those most pages say, the
    article and the question word those the treebank (Universal Dependencies) puts before a noun of that gender, and
    the noun comes before the verb where the treebank mostly says the object of an infinitive so ("den Dienst starten").
    What the sources do not give stays in English. The file is written whole and says where it comes from; one written by hand is
    never replaced. Without -Wiktionary, the words the file already has from it are kept.
.EXAMPLE
    ./tools/Learn-LambekPackWords.ps1 -Pack system -Language es -Wiktionary ../wikt/kaikki.org-dictionary-Spanish.jsonl.gz
.EXAMPLE
    ./tools/Learn-LambekPackWords.ps1 -Pack system -Language es -Tldr ../lambek-corpus/tldr-all
#>
param(
    [Parameter(Mandatory)]
    [string] $Pack,

    [Parameter(Mandatory)]
    [string] $Language,

    # The words of the language in Wiktionary, from kaikki.org (kaikki.org-dictionary-<Language>.jsonl.gz)
    [string] $Wiktionary,

    # tldr-pages with the pages of every platform, at the commit of tools/phrasings.json (outside the repository)
    [string] $Tldr,

    # The treebanks of the language (the train files of Universal Dependencies)
    [string[]] $Treebank,

    [string] $OutFile = (Join-Path $PSScriptRoot "../dsl/$Pack/languages/$Language.json")
)

$ErrorActionPreference = 'Stop'
if (-not $Wiktionary -and -not $Tldr) { throw 'Give -Wiktionary, -Tldr, or both.' }
$root = Join-Path $PSScriptRoot '..'
Import-Module (Join-Path $root 'engine/Lambek/Lambek.psd1') -Force
$names = @{ de = 'German'; es = 'Spanish'; it = 'Italian'; nl = 'Dutch'; pt = 'Portuguese' }
if (-not $names.ContainsKey($Language)) { throw "No Wiktionary name for '$Language'." }
$fold = { param([string] $Word) & (Get-Module Lambek) { param($w) ConvertTo-LambekNormalizedText -Text $w } $Word }

$written = $null
$out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutFile)
if (Test-Path -LiteralPath $out) {
    $written = Get-Content -LiteralPath $out -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable
    if (-not $written.ContainsKey('Learned')) { throw "$out was written by hand: it is not replaced." }
}
if (-not $Wiktionary -and -not $written) { throw "$out has no words from Wiktionary yet: give -Wiktionary." }

$data = Get-Content -LiteralPath (Join-Path $root "dsl/$Pack/pack.json") -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable
$english = $data.Words['en']
$french = $data.Words['fr']

# The senses of each word of a dictionary, by part of speech ("v", "n"), and how the words of the language are spelled
$spelled = @{}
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
            if ($Tongue -eq $Language -and -not $spelled.ContainsKey($key)) { $spelled[$key] = $fields[1] }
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

$agreed = [ordered]@{}
if ($Wiktionary) {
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
    $learned = "tools/Learn-LambekPackWords.ps1: words of WordNet in a sense the English and French words of the pack share, whose first sense in Wiktionary ($(Split-Path $Wiktionary -Leaf), SHA-256 $((Get-FileHash -LiteralPath $Wiktionary -Algorithm SHA256).Hash.ToLowerInvariant())) is that English word"
}
else {
    $learned = $written.Learned
    $paired = @($written.ContainsKey('Paired') ? $written.Paired.Words : @())
    foreach ($word in @($written.Gloss.Keys | Sort-Object)) { if ($word -notin $paired) { $agreed[$word] = $written.Gloss[$word] } }
}

# The same examples in English and in the language: which word says which
$pairs = [Collections.Generic.List[string]]::new()
$evidence = @{}
$nounSaid = @{}
if ($Tldr) {
    $manifest = Get-Content -LiteralPath (Join-Path $root 'tools/phrasings.json') -Raw | ConvertFrom-Json
    $commit = @($manifest.Sources | Where-Object Kind -EQ 'tldr')[0].Commit
    $head = (git -C $Tldr rev-parse HEAD).Trim()
    if ($head -ne $commit) { throw "tldr-pages is at $head, not at the commit of tools/phrasings.json ($commit)." }
    $skipped = @($manifest.Commands.PSObject.Properties.Name)
    $cases = [Collections.Generic.HashSet[string]]::new()
    foreach ($case in (Get-Content -LiteralPath (Join-Path $root 'bench/phrasings.json') -Raw | ConvertFrom-Json).Cases) { [void] $cases.Add((& $fold "$($case.Text)")) }

    # The examples of a page: the command, its places left out, and what is said of it
    $examples = {
        param([string] $File)
        $found = @{}
        $said = $null
        foreach ($line in [IO.File]::ReadLines($File)) {
            if ($line -match '^- (.+)$') { $said = ($Matches[1].TrimEnd(':') -replace '[`\[\]]', '').Trim() }
            elseif ($said -and $line -match '^`(.+)`$') { $found[[regex]::Replace($Matches[1], '\{\{.*?\}\}', '{{}}')] = $said; $said = $null }
        }
        return $found
    }
    # The word that opens an example, and the nouns in it
    $spoken = {
        param([string] $Text, [string] $Tongue)
        & (Get-Module Lambek) {
            param($Text, $Tongue)
            $read = @((Get-LambekFormModel -Language $Tongue).ReadText($Text))
            $forms = @($read | Where-Object { $_.Upos -eq 'NOUN' -and "$($_.Feats)" -match 'Number=(\w+)' } | ForEach-Object { $null = "$($_.Feats)" -match 'Number=(\w+)'; "$(ConvertTo-LambekNormalizedText -Text "$($_.Lemma)")|$($Matches[1])|$($_.Form)" })
            $first = ''
            if ($read.Count -gt 0) { $first = ConvertTo-LambekNormalizedText -Text "$($read[0].Form)" }
            $nouns = @($read | Select-Object -Skip 1 | Where-Object { $_.Upos -eq 'NOUN' } | ForEach-Object { ConvertTo-LambekNormalizedText -Text $(if ($_.Lemma) { "$($_.Lemma)" } else { "$($_.Form)" }) } | Select-Object -Unique)
            return [pscustomobject]@{ First = $first; Nouns = $nouns; Forms = $forms }
        } $Text $Tongue
    }
    $told = @{}
    $count = @{ v = @{ Ours = @{}; Theirs = @{}; Both = @{} }; n = @{ Ours = @{}; Theirs = @{}; Both = @{} } }
    $note = {
        param([hashtable] $Table, [string] $Key, [string] $Page)
        if (-not $Table.ContainsKey($Key)) { $Table[$Key] = [Collections.Generic.HashSet[string]]::new() }
        [void] $Table[$Key].Add($Page)
    }
    foreach ($folder in @($manifest.Languages.$Language.Tldr)) {
        foreach ($page in Get-ChildItem -Path (Join-Path $Tldr "$folder/*/*.md") | Sort-Object FullName) {
            $place = "$($page.Directory.Name)/$($page.Name)"
            $original = Join-Path $Tldr "pages/$place"
            if ($page.BaseName -in $skipped -or -not (Test-Path -LiteralPath $original)) { continue }
            $theirPage = & $examples $page.FullName
            $ourPage = & $examples $original
            foreach ($code in $theirPage.Keys) {
                if (-not $ourPage.ContainsKey($code) -or $cases.Contains((& $fold $theirPage[$code])) -or $cases.Contains((& $fold $ourPage[$code]))) { continue }
                if (-not $told.ContainsKey($ourPage[$code])) { $told[$ourPage[$code]] = & $spoken $ourPage[$code] 'en' }
                $ours = $told[$ourPage[$code]]
                $their = & $spoken $theirPage[$code] $Language
                foreach ($form in @($their.Forms | Where-Object { $_ -match '^[^|]+\|[^|]+\|[^|]+$' })) {
                    $lemma, $number, $shape = $form.Split('|')
                    if (-not $nounSaid.ContainsKey("$lemma|$number|")) { $nounSaid["$lemma|$number|"] = @{} }
                    $nounSaid["$lemma|$number|"][$shape] = 1 + [int] $nounSaid["$lemma|$number|"][$shape]
                }
                foreach ($part in 'v', 'n') {
                    $mine = @($(if ($part -eq 'v') { $ours.First } else { $ours.Nouns }) | Where-Object { $_ })
                    $other = @($(if ($part -eq 'v') { $their.First } else { $their.Nouns }) | Where-Object { $_ })
                    foreach ($word in $mine) { & $note $count[$part].Ours $word $place }
                    foreach ($word in $other) { & $note $count[$part].Theirs $word $place }
                    foreach ($word in $mine) { foreach ($said in $other) { & $note $count[$part].Both "$said|$word" $place } }
                }
            }
        }
    }

    $entriesOf = {
        param([string] $Word)
        $all = @(& (Get-Module Lambek) { param($w, $l) (Get-LambekDictionary -Language $l).Lemmas($w, $l) | ForEach-Object { "$($_.Pos)|$(ConvertTo-LambekNormalizedText -Text $_.Lemma)" } } $Word $Language | Select-Object -Unique)
        # (a form of a verb the dictionary only has as a noun, "stop": the verb the forms learned make of it, "stoppen")
        if ($all.Count -gt 0 -and @($all | Where-Object { $_.StartsWith('v|') }).Count -eq 0) {
            $all += @(& (Get-Module Lambek) { param($w, $l) $m = Get-LambekFormModel -Language $l; $m.Tagger.Classes | Where-Object { $_ -like 'VERB|*' } | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$($m.LemmaFor($w, $_))" } } $Word $Language | Select-Object -Unique | Where-Object { $_ -and $theirs["$_|v"] } | ForEach-Object { "v|$_" })
        }
        $all
    }

    # The words that say an English word of the pack, the surest first
    $found = foreach ($part in 'v', 'n') {
        foreach ($pair in $count[$part].Both.Keys) {
            $said, $word = $pair.Split('|')
            if (-not $english.ContainsKey($word) -or (& $partOf $english[$word]) -ne $part) { continue }
            $pages = $count[$part].Both[$pair].Count
            $share = $pages / $count[$part].Theirs[$said].Count
            if ($pages -lt 3 -or $share -lt 0.5) { continue }
            if ($part -eq 'n' -and $pages / $count[$part].Ours[$word].Count -lt 0.5) { continue }
            [pscustomobject]@{ Part = $part; Said = $said; Word = $word; Pages = $pages; Share = $share }
        }
    }
    foreach ($pair in @($found | Sort-Object @{ Expression = 'Pages'; Descending = $true }, @{ Expression = 'Share'; Descending = $true }, Said, Word)) {
        # (the verb is given as the dictionary has it: "detiene" is "detener")
        $entries = @(& $entriesOf $pair.Said)
        $lemmas = @($entries | Where-Object { $_.StartsWith("$($pair.Part)|") } | ForEach-Object { $_.Substring(2) })
        $meant = @($lemmas | Where-Object { $theirs["$_|$($pair.Part)"] -and $en["$($pair.Word)|$($pair.Part)"] -and $theirs["$_|$($pair.Part)"].Overlaps($en["$($pair.Word)|$($pair.Part)"]) }) | Select-Object -First 1
        if (-not $meant -and $pair.Part -eq 'v' -and $entries.Count -eq 0 -and $pair.Pages -ge 5) { $meant = $pair.Said }
        Write-Verbose "$($pair.Said) = $($pair.Word): $($pair.Pages) pages, $([int] (100 * $pair.Share)) in 100, kept as '$meant'"
        if (-not $meant -or $agreed.Contains($meant)) { continue }
        $agreed[$meant] = $pair.Word
        $pairs.Add($meant)
    }

    # How many pages say each English word with each word kept, whatever else the word says: the usual one is said back
    foreach ($part in 'v', 'n') {
        foreach ($pair in $count[$part].Both.Keys) {
            $said, $word = $pair.Split('|')
            if ($count[$part].Both[$pair].Count -lt 3 -or -not $english.ContainsKey($word) -or (& $partOf $english[$word]) -ne $part) { continue }
            foreach ($lemma in @(@(& $entriesOf $said | Where-Object { $_.StartsWith("$part|") } | ForEach-Object { $_.Substring(2) }) + $said | Select-Object -Unique)) {
                if ($agreed.Contains($lemma) -and $agreed[$lemma] -eq $word) { $evidence["$lemma|$word"] = $count[$part].Both[$pair].Count + [int] $evidence["$lemma|$word"] }
            }
        }
    }
}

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
    Learned  = $learned
}
if ($Tldr) { $file.Paired = [ordered]@{ Source = "tldr-pages $head (CC BY 4.0): words that say the same command in English and in the language, never those of bench/phrasings.json"; Words = @($pairs | Sort-Object) } }
elseif ($written -and $written.ContainsKey('Paired')) { Write-Warning 'The words of tldr-pages are left out: give -Tldr too.' }
$file.Words = $words
$file.Gloss = $gloss
# (of the words that say an English one, the one most pages say)
$usual = [ordered]@{}
foreach ($meaning in @($gloss.Values | Select-Object -Unique | Sort-Object)) {
    $all = @($gloss.Keys | Where-Object { $gloss[$_] -eq $meaning })
    if ($all.Count -lt 2) { continue }
    $best = @($all | Where-Object { $evidence["$_|$meaning"] } | Sort-Object @{ Expression = { $evidence["$_|$meaning"] }; Descending = $true }, @{ Expression = { $_ } })[0]
    if ($best) { $usual[$meaning] = $best }
}
if ($usual.Count -gt 0) { $file.Usual = $usual }
$file.Actions = $actions

# A name the pack reads after the noun of its kind is read after the words of the language for that noun
$rules = [Collections.Generic.List[object]]::new()
$kinds = [Collections.Generic.HashSet[string]]::new()
foreach ($rule in @($data.Entities | Where-Object { $_.Kind -eq 'text' })) {
    if (-not $kinds.Add($rule.Name)) { continue }
    $nouns = @($gloss.Keys | Where-Object { $gloss[$_] -eq $rule.Name })
    # (as they are written, with their accents or without)
    $forms = @(foreach ($noun in $nouns) { $noun; if ($spelled["$noun|n"]) { $spelled["$noun|n"].ToLowerInvariant() } }) | Select-Object -Unique | Sort-Object
    if (@($forms).Count -eq 0) { continue }
    $rules.Add([ordered]@{
            Name     = $rule.Name
            Priority = $rule.Priority
            Kind     = 'text'
            Unknown  = $true
            Pattern  = "(?i)(?<=\b(?:$(@($forms | ForEach-Object { [regex]::Escape($_) }) -join '|'))\s+)(?<v>[A-Za-z0-9][A-Za-z0-9_.@-]*)(?![^\s,;!?])"
        })
}
if ($rules.Count -gt 0) { $file.Entities = $rules }

# The sentences of the actions, of a verb, an article and a noun
if ($Treebank) {
    $before = @{}
    $verbSaid = @{}
    $order = @(0, 0)
    $asked = 0
    $opened = @{}
    $tally = { param([hashtable] $Table, [string] $Key, [string] $Value) if (-not $Table.ContainsKey($Key)) { $Table[$Key] = @{} }; $Table[$Key][$Value] = 1 + [int] $Table[$Key][$Value] }
    $feature = { param([string] $Feats, [string] $Name) if ("|$Feats|" -match "\|$Name=([^|]+)\|") { $Matches[1] } else { '' } }
    foreach ($bank in $Treebank) {
        $sentence = [Collections.Generic.List[string[]]]::new()
        foreach ($line in @([IO.File]::ReadLines((Resolve-Path -LiteralPath $bank).Path)) + '') {
            if ($line) {
                if ($line[0] -eq '#') { continue }
                $fields = $line.Split([char] 9)
                if ($fields[0] -match '^\d+$') { $sentence.Add($fields) }
                continue
            }
            for ($i = 0; $i -lt $sentence.Count; $i++) {
                $token = $sentence[$i]
                if ($token[3] -eq 'VERB') { $lemma = & $fold $token[2]; $verbSaid[$lemma] = 1 + [int] $verbSaid[$lemma] }
                if ($token[3] -eq 'NOUN') {
                    $number = & $feature $token[5] 'Number'
                    $case = & $feature $token[5] 'Case'
                    $gender = & $feature $token[5] 'Gender'
                    & $tally $nounSaid "$(& $fold $token[2])|$number|" $token[1]
                    & $tally $nounSaid "$(& $fold $token[2])|gender" $gender
                    if ($i -gt 0 -and $sentence[$i - 1][3] -eq 'DET' -and $case -in '', 'Acc') {
                        $article = $sentence[$i - 1]
                        $kind = $(if ((& $feature $article[5] 'PronType') -eq 'Int') { 'Int' } else { & $feature $article[5] 'Definite' })
                        if ($kind) { & $tally $before "$kind|$gender|$number" $article[1].ToLowerInvariant() }
                    }
                }
                # (the object of an infinitive, before or after it)
                if ($token[7] -eq 'obj' -and $token[3] -eq 'NOUN') {
                    $head = $sentence[[int] $token[6] - 1]
                    if ((& $feature $head[5] 'VerbForm') -eq 'Inf') { $order[$(if ($i -lt [int] $token[6] - 1) { 0 } else { 1 })]++ }
                }
            }
            if ($sentence.Count -gt 0 -and $sentence[-1][1] -eq '?') {
                $asked++
                foreach ($mark in @($sentence | Where-Object { $_[3] -eq 'PUNCT' -and $_[1] -notmatch '^[\w,.?!:;"''-]+$' } | ForEach-Object { $_[1] } | Select-Object -Unique)) { $opened[$mark] = 1 + [int] $opened[$mark] }
            }
            $sentence.Clear()
        }
    }
    $most = { param([hashtable] $Table) if ($Table) { @($Table.Keys | Sort-Object @{ Expression = { $Table[$_] }; Descending = $true }, @{ Expression = { $_ } })[0] } }
    $opening = @($opened.Keys | Where-Object { 2 * $opened[$_] -ge $asked }) -join ''
    $capital = { param([string] $Text) $Text.Substring(0, 1).ToUpperInvariant() + $Text.Substring(1) }

    # The word of the language for an English one: the one most pages say, or the only one, or the verb the treebank says
    # most (a noun rare in the pages may well mean something else: "Verfahren" is no process of a computer)
    $sayWord = {
        param([string] $Word, [string] $Part)
        $all = @($gloss.Keys | Where-Object { $gloss[$_] -eq $Word -and $theirs["$_|$Part"] })
        $best = @($all | Where-Object { $evidence["$_|$Word"] } | Sort-Object @{ Expression = { $evidence["$_|$Word"] }; Descending = $true }, @{ Expression = { $_ } })[0]
        if ($best) { $best } elseif ($all.Count -eq 1) { $all[0] }
        elseif ($Part -eq 'v') { @($all | Where-Object { $verbSaid[$_] } | Sort-Object @{ Expression = { $verbSaid[$_] }; Descending = $true }, @{ Expression = { $_ } })[0] }
    }
    # An article and a noun ("the service", "Which service"), as the treebank says them
    $sayNoun = {
        param([string] $Kind, [string] $Word, [string] $Number)
        $noun = & $sayWord $Word 'n'
        if (-not $noun) { return }
        $form = & $most $nounSaid["$noun|$Number|"]
        $gender = & $most $nounSaid["$noun|gender"]
        # (a plural may have no gender: "de services")
        $article = & $most ($before["$Kind|$gender|$Number"] ?? $before["$Kind||$Number"])
        if ($form -and $article) { "$article $form" }
    }
    $phrase = {
        param([string] $Verb, [string] $Kind, [string] $Word, [string] $Number, [string] $Tail)
        $act = & $sayWord $Verb 'v'
        $thing = & $sayNoun $Kind $Word $Number
        if (-not $act -or -not $thing) { return }
        $act = $spelled["$act|v"] ?? $act
        if ($order[0] -gt $order[1]) { @($thing, $Tail, $act) | Where-Object { $_ } } else { @("$act $thing", $Tail) | Where-Object { $_ } }
    }
    # What is asked for a value or a kind of thing ("Which service?")
    $ask = {
        param([string] $Question)
        if ($Question -notmatch '^Which (?<noun>[a-z]+)\?') { return }
        $noun = $Matches['noun']
        $which = & $sayNoun 'Int' $noun 'Sing'
        if (-not $which) { $which = & $most $nounSaid["$(& $sayWord $noun 'n')|Sing|"] }
        if ($which) { "$opening$(& $capital $which)?" }
    }
    $types = [ordered]@{}
    foreach ($base in @($data.Types.Keys | Sort-Object)) {
        $which = & $ask "$($data.Types[$base]['en'])"
        if ($which) { $types[$base] = $which }
    }
    if ($types.Count -gt 0) { $file.Types = $types }
    # (where the object stands first, the verb is typed after its thing too)
    if ($order[0] -gt $order[1]) {
        foreach ($word in @($words.Keys)) { $words[$word] = @(@($words[$word]) + @($words[$word] | Where-Object { $_ -match '^s (\w+)\^l$' } | ForEach-Object { $_ -replace '^s (\w+)\^l$', '$1^r s' }) | Select-Object -Unique) }
    }
    foreach ($action in @($data.Actions)) {
        $questions = [ordered]@{}
        foreach ($parameter in @($action.Parameters | Where-Object { $_.ContainsKey('Question') })) {
            $which = & $ask $parameter.Question['en']
            if ($which) { $questions[$parameter.Name] = [ordered]@{ Question = $which } }
        }
        if ($questions.Count -gt 0) {
            if (-not $actions.Contains($action.Id)) { $actions[$action.Id] = [ordered]@{} }
            $actions[$action.Id].Parameters = $questions
        }

        $lines = @($action.Say['en'])
        # (the parts said when no value is set)
        $bare = (@($lines | Where-Object { $_ -notmatch '^\?' -and $_ -notmatch '^\{' } | ForEach-Object { $_ -replace '^(?:![A-Za-z]+ )+', '' }) -join ' ').Trim()
        $value = "$(@($lines | Where-Object { $_ -match '^\{[A-Za-z]+\}$' }) | Select-Object -First 1)"
        if ($bare -notmatch '^(?<verb>[a-z]+) the (?<noun>[a-z]+)$') { continue }
        $verb = $Matches['verb']
        $noun = $Matches['noun']
        $number = 'Sing'
        if (-not $english.ContainsKey($noun) -or $noun -match '(?:ss)?es$|s$') {
            foreach ($one in ($noun -replace 's$', ''), ($noun -replace 'es$', '')) { if ($english.ContainsKey($one) -and "$one" -cne $noun) { $noun = $one; $number = 'Plur'; break } }
        }
        $say = @(& $phrase $verb 'Def' $noun $number $value)
        if ($say.Count -eq 0) { continue }
        if (-not $actions.Contains($action.Id)) { $actions[$action.Id] = [ordered]@{} }
        $own = $actions[$action.Id]
        $own.Say = $say
        $title = $(if ($number -eq 'Plur') { $say } else { @(& $phrase $verb 'Ind' $noun $number '') })
        if (@($title).Count -gt 0) { $own.Title = & $capital (@($title) -join ' ') }
    }
    $file.Said = "articles, question words and word order of $(@($Treebank | ForEach-Object { "$(Split-Path $_ -Leaf) $((Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash.ToLowerInvariant())" }) -join ', ')"
}
# The plural of a noun, as the treebank or the pages say it, is that noun
$plurals = [ordered]@{}
foreach ($noun in @($words.Keys | Where-Object { $theirs["$_|n"] -and $nounSaid.ContainsKey("$_|Plur|") } | Sort-Object)) {
    foreach ($form in @($nounSaid["$noun|Plur|"].Keys | ForEach-Object { & $fold $_ } | Select-Object -Unique | Sort-Object)) {
        if ($form -match '^\p{L}{3,}$' -and -not $words.Contains($form) -and -not $plurals.Contains($form) -and -not $theirs["$form|v"]) { $plurals[$form] = $noun }
    }
}
if ($plurals.Count -gt 0) { $file.BaseForms = $plurals }

New-Item -ItemType Directory -Path (Split-Path $out -Parent) -Force | Out-Null
[IO.File]::WriteAllText($out, (ConvertTo-Json -InputObject $file -Depth 6) + "`n", [Text.UTF8Encoding]::new($false))
Write-Output ("  {0} {1}: {2} words ({3})" -f $Pack, $Language, $words.Count, (@($agreed.Keys | Sort-Object | ForEach-Object { "$_ $($agreed[$_])" }) -join ', '))
