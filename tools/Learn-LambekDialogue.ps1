#Requires -Version 7.6
<#
.SYNOPSIS
    Lambek learns the words it talks with in a language that has no dialogue written for it, to be told rules and
    facts and to answer about them: engine/Lambek/Data/Forms/<language>.dialogue.json. Nothing in it is written by hand.
.DESCRIPTION
    - The small words, from the tags of the forms model of the language: its articles are the words most often tagged
      DET with PronType=Art, its speaker the pronouns tagged Person=1 and Number=Sing, and so on (Native/DialogueWords.cs);
      kept only when said at least -Least times in the sentences of the language, so that a word of another language
      quoted in its treebanks ("the" in German) is not one of them.
    - The word that says whose ("von"), from the sentences translated from English: the preposition met the most often
      where English says "of"; and the words that join two things and say both ("und", "sondern"), the conjunctions
      met the most often where English says "and" and "but"; and the words that compare, met where it says "more",
      "less" and "than"; and the words that tell what someone believes or knows ("glauben", "wissen", "dass"), met
      where it says "believe", "think", "know" and "that", and the word of a condition ("wenn"), where it says "if";
      and the verb that asks to forget ("vergessen"), from the dictionaries: the one sharing the most senses with "forget";
      and the words of time ("vor", "nach", "gestern"), where it says "before", "after", "yesterday", "today", "tomorrow";
      and the two words that say not of both ("weder ... noch"), where it says "neither ... nor"; and the two that say
      as much ("so ... wie"), where it says "as ... as"; and the words that ask where ("wo") and what ("was"), where
      it says "where" and "what".
      The verbs that are not what a sentence says (its copulas and auxiliaries), from the same tags and from its words
      of logic (<language>.logic).
    - What it answers, from the sentences translated from English (Tatoeba): "Yes." is "Ja.", "No." is "Nein.",
      "I don't know." is "Ich weiss nicht.", "I understand." is "Ich verstehe.", "Why?" is "Warum?", "That can't be
      true." is "Das kann nicht wahr sein." (said before sentences told that cannot all be true), and "I forgot it." is
      "Ich habe es vergessen." (said before a thing told that it forgets). Short answers, the
      proof after them: a sentence that is not said in the translated sentences is not said.
    - The words that take back what was told ("Nein", "Ich habe mich geirrt", "Eigentlich"), from the same sentences:
      the language's "No.", its "I was wrong.", and how it opens a sentence where English opens it with "Actually"
      (with or without a comma after it).
    - How it says that one is of a kind ("Rex ist ein Tier"), from the same sentences: the form of the copula for one
      the most often after a name ("Tom ist", "Tom es") when the English side says "Tom is".

    The keys are those of the dialogue of English, the language the engine is written for; a key Lambek cannot learn
    yet is left empty, and what it would say is not said.
.EXAMPLE
    ./tools/Learn-LambekDialogue.ps1 -Language de -English ../tatoeba/Tatoeba.de-en.en -Other ../tatoeba/Tatoeba.de-en.de -Treebank ./ud/de_gsd-ud-train.conllu
#>
param(
    [Parameter(Mandatory)]
    [string] $Language,

    # The English side and the side of the language, one sentence a line, the same line for the same pair
    [Parameter(Mandatory)]
    [string] $English,

    [Parameter(Mandatory)]
    [string] $Other,

    # Treebanks of the language (CoNLL-U)
    [Parameter(Mandatory)]
    [string[]] $Treebank,

    # The least times a small word must be said in the sentences of the language
    [int] $Least = 100,

    [string] $OutFile = (Join-Path $PSScriptRoot "../engine/Lambek/Data/Forms/$Language.dialogue.json")
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Path $PSScriptRoot -Parent
$env:LAMBEK_DATA = Join-Path ([IO.Path]::GetTempPath()) "lambek-dialogue-$PID"
Import-Module (Join-Path $root 'engine/Lambek/Lambek.psd1') -Force

$module = Get-Module Lambek
$model = & $module { param($l) Get-LambekFormModel -Language $l } $Language
if (-not $model) { throw "No forms model for '$Language': learn it first (tools/Build-LambekForms.ps1)." }
$logic = & $module { param($l) Get-LambekLogicWord -Language $l } $Language
if (-not $logic) { throw "No words of logic for '$Language': learn them first (tools/Learn-LambekLogicWords.ps1)." }
$treebanks = @(foreach ($path in $Treebank) { [IO.Path]::GetFullPath($path) })
$englishSide = [IO.File]::ReadAllLines([IO.Path]::GetFullPath($English))
$otherSide = [IO.File]::ReadAllLines([IO.Path]::GetFullPath($Other))

# The keys: those of the dialogue of English, every value empty
$shape = (Get-Content -LiteralPath (Join-Path $root 'engine/Lambek/Data/Languages/en.json') -Raw | ConvertFrom-Json -AsHashtable).Dialogue
function Clear-Value {
    param($Value)
    if ($Value -is [string]) { return '' }
    if ($Value -is [System.Collections.IDictionary]) {
        $empty = [ordered]@{}
        foreach ($key in $Value.Keys) { $empty[$key] = Clear-Value $Value[$key] }
        return $empty
    }
    if ($Value -is [System.Collections.IEnumerable]) { return , @() }
    return $Value
}
$dialogue = Clear-Value $shape

# The small words
$lists = [LambekDialogueWords]::Lists($model, $otherSide, $Least)
$of = @([LambekDialogueWords]::Aligned($englishSide, $otherSide, 'of', [string[]] $lists['Prepositions'], 20, 12) | Where-Object { $_ })
# (with the forms it is written in with an article: "vom" is "von dem")
$ofForms = @($of) + @($model.Contractions.Keys | Where-Object { $parts = @($model.Contractions[$_] -split ' '); $parts.Count -eq 2 -and $parts[0] -in $of -and $parts[1] -in $lists['Articles'] })
# A language that does not tag the number of its pronouns ("ik"): the speaker is the one of them met more with "I"
# or "me" than with "we" or "us" in the translated sentences
if ($lists['Speaker'].Count -eq 0) {
    $lists['Speaker'] = [string[]] @(foreach ($word in $lists['Speakers']) {
            $one = [LambekDialogueWords]::With($englishSide, $otherSide, [string[]] @('i', 'me', 'my'), $word, 12)
            $many = [LambekDialogueWords]::With($englishSide, $otherSide, [string[]] @('we', 'us', 'our'), $word, 12)
            if ($one[0] -gt $many[0]) { $word }
        })
}
$copulas = @($logic.Copulas)
$auxiliaries = @(foreach ($form in $lists['Auxiliaries']) { $model.LemmaFor($form, @($model.Tags[$form])[0]) }) | Sort-Object -Unique
function Get-LambekLearnedComparative {
    param([string[]] $English, [string[]] $Other, [object] $Model, [object] $EnglishModel, [string[]] $Than, [string[]] $More)

    # The adjectives said in their comparative by themselves (Comparing.Comparatives), as above
    $tagsOf = {
        param($found, [string] $word)
        $tags = $null
        if ($found -and $found.Tags.TryGetValue($word, [ref] $tags)) { return @($tags) }
        return @()
    }
    $thanSet = @($Than | ForEach-Object { "$_".ToLowerInvariant() })
    $moreSet = @($More | ForEach-Object { "$_".ToLowerInvariant() })
    $counts = @{}
    for ($i = 0; $i -lt [Math]::Min($English.Count, $Other.Count); $i++) {
        $said = @($English[$i].ToLowerInvariant() -split "[^\p{L}']+" | Where-Object { $_ })
        $at = [Array]::IndexOf($said, 'than')
        if ($at -lt 1) { continue }
        if (@(& $tagsOf $EnglishModel $said[$at - 1] | Where-Object { "$_" -match '^ADJ\|.*Degree=Cmp' }).Count -eq 0) { continue }
        $words = @($Other[$i].ToLowerInvariant() -split "[^\p{L}]+" | Where-Object { $_ })
        for ($j = 1; $j -lt $words.Count; $j++) {
            if ($words[$j] -notin $thanSet -and (ConvertTo-LambekLearnedPlain $words[$j]) -notin $thanSet) { continue }
            $before = $words[$j - 1]
            if ($before -in $moreSet -or (ConvertTo-LambekLearnedPlain $before) -in $moreSet) { continue }
            if ($j -ge 2 -and ($words[$j - 2] -in $moreSet -or (ConvertTo-LambekLearnedPlain $words[$j - 2]) -in $moreSet)) { continue }
            if (@(& $tagsOf $Model $before | Where-Object { "$_".StartsWith('ADJ|') }).Count -eq 0) { continue }
            $counts[$before] = 1 + $(if ($counts.ContainsKey($before)) { $counts[$before] } else { 0 })
        }
    }
    return @($counts.Keys | Where-Object { $counts[$_] -ge 5 } | Sort-Object)
}

function ConvertTo-LambekLearnedPlain {
    param([string] $Word)
    # (a word without its accents, as the words learned are kept)
    $decomposed = $Word.Normalize([Text.NormalizationForm]::FormD)
    return (-join @($decomposed.ToCharArray() | Where-Object { [Globalization.CharUnicodeInfo]::GetUnicodeCategory($_) -ne [Globalization.UnicodeCategory]::NonSpacingMark })).ToLowerInvariant()
}

$plain = { param($words) @($words | ForEach-Object { & $module { param($t) ConvertTo-LambekNormalizedText -Text $t } $_ } | Where-Object { $_ } | Sort-Object -Unique) }

$categories = $dialogue['Categories']
$categories['Articles'] = & $plain $lists['Articles']
$categories['Definite'] = & $plain (@($lists['Definite']) + @($lists['Demonstratives']))
$categories['Of'] = & $plain $ofForms
$negated = @(if ($logic.Negated) { $logic.Negated }) + @($logic.Elided.Values)
$categories['ObjectArticles'] = & $plain (@($lists['Articles']) + $negated)
$categories['Speaker'] = & $plain $lists['Speaker']
$categories['Addressee'] = & $plain $lists['Addressee']
$categories['Lead'] = & $plain $lists['Conjunctions']
$categories['NotVerbs'] = & $plain (@($copulas) + @($auxiliaries))

$general = $dialogue['General']
$general['Owners'] = & $plain $lists['Owners']
# (the words that say the one who speaks has it, "mein", "mio": the forms of the one met the most often where English
# says "my", among the words that say whose; some treebanks do not tag their person, "mio")
$my = [LambekDialogueWords]::Aligned($englishSide, $otherSide, 'my', [string[]] $lists['Owners'], 20, 12)
$general['Mine'] = @()
if ($my) {
    $myLemma = $model.LemmaFor($my, @($model.Tags[$my])[0])
    $general['Mine'] = & $plain @($lists['Owners'] | Where-Object { $model.LemmaFor($_, @($model.Tags[$_])[0]) -eq $myLemma })
}
# (and the words that say the one spoken to has it, "dein", "tuo": the forms of the one met the most often where English
# says "your", among the words that say whose; some treebanks do not tag their person either)
$your = [LambekDialogueWords]::Aligned($englishSide, $otherSide, 'your', [string[]] $lists['Owners'], 20, 12)
$general['Yours'] = @()
if ($your) {
    $yourLemma = $model.LemmaFor($your, @($model.Tags[$your])[0])
    $general['Yours'] = & $plain @($lists['Owners'] | Where-Object { $model.LemmaFor($_, @($model.Tags[$_])[0]) -eq $yourLemma })
}
$general['Speakers'] = & $plain $lists['Speakers']
$general['Addressee'] = & $plain $lists['Addressee']
# (the verbs as the language says them right after the one spoken to, "je hebt", "voce tem", and right after the one
# who speaks, "ik heb", "eu tenho": in the translated sentences where English opens with "you" (with "I"), the first
# word one of those learned for him (for the speaker) and the next a verb its forms model reads as conjugated; for
# each verb and tense ("hebben|Pres"), the pair met the most often, at least twice. What Lambek says back to the user,
# and reads back, with a verb its treebanks never tagged for the person, or never saw for him)
function Get-LambekLearnedPerson {
    param([string[]] $English, [string[]] $Other, [object] $Model, [string] $Opens, [string[]] $Subjects)
    $met = @{}
    $them = @($Subjects | ForEach-Object { "$_".ToLowerInvariant() })
    for ($k = 0; $k -lt [math]::Min($English.Count, $Other.Count); $k++) {
        if ($English[$k] -notmatch "^\s*(?i:$Opens)\s") { continue }
        $pair = [regex]::Match($Other[$k], '^\s*(\p{L}+)\s+(\p{L}+)')
        if (-not $pair.Success -or $pair.Groups[1].Value.ToLowerInvariant() -notin $them) { continue }
        $read = @($Model.Read([string[]] @($pair.Groups[1].Value, $pair.Groups[2].Value)))
        if ($read.Count -ne 2 -or "$($read[1].Upos)" -notin 'VERB', 'AUX' -or "|$($read[1].Feats)|" -match '\|VerbForm=(Inf|Part|Ger|Conv)\|') { continue }
        # (said by one of one: the word read as a subject, one, never a word for him as an object or for several,
        # "te", "voi", "ustedes"; and the verb not said of several)
        $who = "|$($read[0].Feats)|"
        if ("$($read[0].Upos)" -ne 'PRON' -or $who -match '\|(Clitic=Yes|Reflex=Yes|Poss=Yes|Number=Plur)\|' -or ($who -match '\|Case=' -and $who -notmatch '\|Case=([\w,]*\b)?Nom\b')) { continue }
        if ("|$($read[1].Feats)|" -match '\|Number=Plur\|') { continue }
        $verbLemma = "$($read[1].Lemma)".ToLowerInvariant()
        if (-not $verbLemma) { continue }
        # (kept with its tense: "je hebt" for now, "je had" for before)
        $verbLemma += "|$(if ("|$($read[1].Feats)|" -match '\|Tense=(\w+)\|') { $Matches[1] })"
        $said = "$($pair.Groups[1].Value.ToLowerInvariant()) $($pair.Groups[2].Value.ToLowerInvariant())"
        if (-not $met.ContainsKey($verbLemma)) { $met[$verbLemma] = @{} }
        $met[$verbLemma][$said] = 1 + $(if ($met[$verbLemma].ContainsKey($said)) { $met[$verbLemma][$said] } else { 0 })
    }
    $learned = [ordered]@{}
    foreach ($verbLemma in @($met.Keys | Sort-Object)) {
        $best = @($met[$verbLemma].GetEnumerator() | Sort-Object { -$_.Value }, { $_.Key })[0]
        if ($best.Value -ge 2) { $learned[$verbLemma] = $best.Key }
    }
    return $learned
}
$general['Addressed'] = Get-LambekLearnedPerson -English $englishSide -Other $otherSide -Model $model -Opens 'you' -Subjects $lists['Addressee']
$general['Speaking'] = Get-LambekLearnedPerson -English $englishSide -Other $otherSide -Model $model -Opens 'i' -Subjects $lists['Speaker']
$general['Pronouns'] = & $plain $lists['Pronouns']
# (the words that say whose are said before a noun as the others are, Dutch "mijn" too)
$general['Determiners'] = & $plain (@($lists['Determiners']) + @($lists['Owners']))
$general['Prepositions'] = & $plain $lists['Prepositions']
$general['Auxiliaries'] = & $plain $lists['Auxiliaries']
$general['Negations'] = & $plain $lists['Negations']
$general['Conjunctions'] = & $plain $lists['Conjunctions']
# (those that say both: the one met the most often where English says "and", and where it says "but"; never the one
# where it says "or", which says one of them)
$general['And'] = & $plain @($(foreach ($word in 'and', 'but') { [LambekDialogueWords]::Aligned($englishSide, $otherSide, $word, [string[]] $lists['Conjunctions'], 20, 12) }) | Where-Object { $_ } | Select-Object -Unique)
# (the words that compare: those met the most often where English says "more" and "less", among the words its
# treebanks tag as adverbs, and where it says "than", among those they tag as prepositions or conjunctions)
$tagged = { param($pattern) [string[]] @($model.Tags.Keys | Where-Object { @($model.Tags[$_] | Where-Object { "$_" -match $pattern }).Count -gt 0 } | Sort-Object) }
[string[]] $adverbs = & $tagged '^ADV\|'
[string[]] $links = & $tagged '^(ADP|SCONJ|CCONJ)\|'
# (the word that says not: the one met the most often where English says "not", among the words its treebanks tag as
# adverbs or particles; some treebanks do not mark it Polarity=Neg, "niet")
$general['Not'] = & $plain @([LambekDialogueWords]::Aligned($englishSide, $otherSide, 'not', ([string[]] (& $tagged '^(ADV|PART)\|')), 20, 12) | Where-Object { $_ })
# (the word that says one of them: the one met the most often where English says "or", among the words its treebanks
# tag as conjunctions; never one of those that say both)
$general['Or'] = & $plain @([LambekDialogueWords]::Aligned($englishSide, $otherSide, 'or', ([string[]] (& $tagged '^CCONJ\|')), 20, 12) | Where-Object { $_ -and $_ -notin @($general['And']) })
# (the two words that say not of both: the pair met the most often where English says "neither" and then "nor", among
# the words its treebanks tag as conjunctions or adverbs, in the order said: "weder ... noch", "ni ... ni"; none when
# no pair is met so often)
[string[]] $pair = [LambekDialogueWords]::AlignedPair($englishSide, $otherSide, 'neither', 'nor', ([string[]] (& $tagged '^(CCONJ|ADV)\|')), 5, 20)
$general['Neither'] = & $plain @(if ($pair) { $pair[0] })
$general['Nor'] = & $plain @(if ($pair) { $pair[1] })
# (the words that say how many at least, at most and exactly, before a number: the run of one to three words met the
# most often where English says "at least", "at most", "exactly" (LambekDialogueWords.AlignedRun); "at most" is rare,
# so looked for in longer pairs and kept from three of them; none when nothing is found)
$general['Counting'] = [ordered]@{
    AtLeast = & $plain @([LambekDialogueWords]::AlignedRun($englishSide, $otherSide, 'at least', 3, 10, 12) | Where-Object { $_ })
    AtMost = & $plain @([LambekDialogueWords]::AlignedRun($englishSide, $otherSide, 'at most', 3, 3, 20) | Where-Object { $_ })
    Exactly = & $plain @([LambekDialogueWords]::AlignedRun($englishSide, $otherSide, 'exactly', 3, 10, 12) | Where-Object { $_ })
}
# (the words that say something is there, at the head of a sentence and before how many: the run of one to three words
# met the most often where English says "there is", and where it says "there are"; "es gibt", "hay", "ci sono")
$general['Exist'] = & $plain @($(foreach ($asked in 'there is', 'there are') { [LambekDialogueWords]::AlignedRun($englishSide, $otherSide, $asked, 3, 10, 12) }) | Where-Object { $_ } | Select-Object -Unique)
# (the words that ask how many: the run met the most often where English says "how many", and the forms that begin as
# its last word does but for its last two letters and are tagged as words that ask, of more than one: "cuantas" with
# "cuantos", "quante" with "quanti")
$howMany = @()
$how = [LambekDialogueWords]::AlignedRun($englishSide, $otherSide, 'how many', 3, 10, 12)
if ($how) {
    $parts = @($how -split ' ')
    $lastWord = $parts[-1]
    $head = @($parts | Select-Object -SkipLast 1)
    $stem = $lastWord.Substring(0, [Math]::Max(1, $lastWord.Length - 2))
    $howMany = @(@($how) + @(foreach ($form in $model.Tags.Keys) {
                if (-not $form.StartsWith($stem) -or $form -eq $lastWord -or $form.Length -ne $lastWord.Length) { continue }
                if (@($model.Tags[$form] | Where-Object { "$_" -match 'PronType=[^|]*Int' -and "$_" -match 'Number=Plur' }).Count -gt 0) { (@($head) + @($form)) -join ' ' }
            }))
}
$general['HowMany'] = & $plain $howMany
# (the words that tell what someone believes or knows: the verbs met the most often where English says "believe",
# "think", "know", among the words its treebanks tag as verbs, kept as their lemmas; the word met the most often where
# it says "that", and the one where it says "if", among those they tag as conjunctions of a clause)
[string[]] $verbs = & $tagged '^VERB\|'
[string[]] $clauses = & $tagged '^SCONJ\|'
$lemmas = {
    param([string[]] $asked)
    @(foreach ($word in $asked) {
            $form = [LambekDialogueWords]::Aligned($englishSide, $otherSide, $word, $verbs, 20, 12)
            if ($form) { $model.LemmaFor($form, 'VERB') }
        })
}
# (and the verb that asks to forget, from the dictionaries, whose senses are shared by the languages: the verb of the
# language that shares the most senses with English "forget", one word, and of those the one said the most often in
# the sentences of the language; its forms are read with the dictionary when it is said, "vergiss")
$book = & $module { param($l) Get-LambekDictionary -Language $l } $Language
$english = & $module { Get-LambekDictionary -Language 'en' }
$forgetting = @()
if ($book -is [LambekDictionary] -and $english -is [LambekDictionary]) {
    $shared = @{}
    foreach ($sense in @($english.Senses('forget', 'en', 'v'))) {
        foreach ($member in @($book.Members($sense, $Language) | Select-Object -Unique)) {
            if ($member -match '[_\s-]') { continue }
            $shared[$member] = 1 + $(if ($shared.ContainsKey($member)) { $shared[$member] } else { 0 })
        }
    }
    if ($shared.Count -gt 0) {
        $most = ($shared.Values | Measure-Object -Maximum).Maximum
        $best = @($shared.Keys | Where-Object { $shared[$_] -eq $most })
        $said = @{}
        foreach ($one in $best) { $said[$one] = 0 }
        foreach ($line in $otherSide) {
            foreach ($word in ($line.ToLowerInvariant() -split '[^\p{L}]+')) { if ($word -and $said.ContainsKey($word)) { $said[$word]++ } }
        }
        $forgetting = @($best | Sort-Object { -$said[$_] }, { $_ } | Select-Object -First 1)
    }
}
$general['Attitudes'] = [ordered]@{
    Believing = & $plain (& $lemmas 'believe', 'believes', 'think', 'thinks')
    Forgetting = & $plain $forgetting
    Knowing = & $plain (& $lemmas 'know', 'knows')
    That = & $plain @([LambekDialogueWords]::Aligned($englishSide, $otherSide, 'that', $clauses, 20, 12) | Where-Object { $_ })
}
$general['Conditions'] = & $plain @([LambekDialogueWords]::Aligned($englishSide, $otherSide, 'if', $clauses, 20, 12) | Where-Object { $_ })
# (the verb that says one has something, "ich habe 3 Katzen": the one met the most often where English says "have",
# among the words its treebanks tag as verbs or as verbs that help, kept as its lemma)
[string[]] $having = & $tagged '^(VERB|AUX)\|'
$had = [LambekDialogueWords]::Aligned($englishSide, $otherSide, 'have', $having, 20, 12)
if ($had) { $dialogue['Problems']['Have'] = "$(@(& $plain @($model.LemmaFor($had, 'VERB')))[0])" }
# (the words that put one thing done before or after another: the run of words met the most often where English says
# "before", "after", and the preposition, never the one that says whose ("de", "di"); and the days counted from today,
# met where it says "yesterday", "today", "tomorrow")
[string[]] $prepositions = & $tagged '^ADP\|'
$apart = { param($words) @($words | Where-Object { $_ -and $_ -notin $of }) }
$general['Time'] = [ordered]@{
    Before = & $plain (& $apart @([LambekDialogueWords]::AlignedRun($englishSide, $otherSide, 'before', 2, 10, 12), [LambekDialogueWords]::Aligned($englishSide, $otherSide, 'before', $prepositions, 20, 12)))
    After = & $plain (& $apart @([LambekDialogueWords]::AlignedRun($englishSide, $otherSide, 'after', 2, 10, 12), [LambekDialogueWords]::Aligned($englishSide, $otherSide, 'after', $prepositions, 20, 12)))
}
$dialogue['Times'] = [ordered]@{}
foreach ($day in @(@('yesterday', -1), @('today', 0), @('tomorrow', 1))) {
    $said = [LambekDialogueWords]::AlignedRun($englishSide, $otherSide, $day[0], 2, 10, 12)
    if ($said) { $dialogue['Times'][(@(& $plain @($said))[0])] = "day:$($day[1])" }
}
# (and the two that say as much: the pair met the most often where English says "as" and then "as" again, "as tall
# as", among the words its treebanks tag as adverbs, prepositions or conjunctions, never one that says not ("non"
# before "come" is met where English says "not as tall as"), in the order said: "so ... wie", "tanto ... quanto")
[string[]] $saidNot = @([string[]] (& $tagged '(Polarity|PronType)=Neg')) + @($general['Not'])
[string[]] $equal = [LambekDialogueWords]::AlignedPair($englishSide, $otherSide, 'as', 'as', [string[]] @(& $tagged '^(ADV|ADP|SCONJ|CCONJ)\|' | Where-Object { $_ -notin $saidNot }), 5, 20)
$general['Comparing'] = [ordered]@{
    More = & $plain @([LambekDialogueWords]::Aligned($englishSide, $otherSide, 'more', $adverbs, 20, 12) | Where-Object { $_ })
    Less = & $plain @([LambekDialogueWords]::Aligned($englishSide, $otherSide, 'less', $adverbs, 20, 12) | Where-Object { $_ })
    Than = & $plain @([LambekDialogueWords]::Aligned($englishSide, $otherSide, 'than', $links, 20, 12) | Where-Object { $_ })
    As = & $plain @(if ($equal) { $equal[0] })
    Like = & $plain @(if ($equal) { $equal[1] })
}
# (and the adjectives said in their comparative by themselves, "maior", "migliore", which its treebanks do not mark
# Degree=Cmp: the words they tag as adjectives met just before the word for "than", with no word for "more" or "less"
# before them, where English says one of its comparatives just before "than" ("bigger than"); each met five times)
$general['Comparing']['Comparatives'] = & $plain (Get-LambekLearnedComparative -English $englishSide -Other $otherSide -Model $model `
        -EnglishModel (& $module { Get-LambekFormModel -Language 'en' }) -Than @($general['Comparing']['Than']) -More (@($general['Comparing']['More']) + @($general['Comparing']['Less'])))
$general['NounLinks'] = & $plain $ofForms
foreach ($name in 'Speakers', 'Addressee', 'Articles', 'Determiners') { if ($dialogue.Contains($name)) { $dialogue[$name] = $general[$(if ($name -eq 'Articles') { 'Determiners' } else { $name })] } }
$dialogue['Articles'] = & $plain $lists['Definite']
$dialogue['Asked'] = & $plain $lists['Interrogatives']
$dialogue['QuestionStarts'] = & $plain $lists['Interrogatives']
# (and the word that asks where, met the most often where English says "where", among the words its treebanks tag as
# adverbs or pronouns: "waar", "wo", "donde"; a question it opens asks what place was told with the rest of it)
$dialogue['AskWhere'] = & $plain @([LambekDialogueWords]::Aligned($englishSide, $otherSide, 'where', [string[]] (& $tagged '^(ADV|PRON)\|'), 20, 12) | Where-Object { $_ })
# (and the word that asks what, met the most often where English says "what", among the words its treebanks tag as
# pronouns: "wat", "was", "que"; a question it opens with a verb asks what was told done with the rest of it)
$dialogue['AskWhat'] = & $plain @([LambekDialogueWords]::Aligned($englishSide, $otherSide, 'what', [string[]] (& $tagged '^PRON\|'), 20, 12) | Where-Object { $_ })

# What it answers: the sentences the language says for the English ones
$phrase = { param([string] $Asked) [LambekDialogueWords]::Phrase($englishSide, $otherSide, $Asked) }
$yes = & $phrase 'Yes.'
$no = & $phrase 'No.'
$unknown = & $phrase "I don't know."
$understood = & $phrase 'I understand.'
$why = & $phrase 'Why?'
# (what it says of sentences told that cannot all be true, before them: the sentence the language says for "That can't
# be true.", or "That cannot be true.")
$cannot = & $phrase "That can't be true."
if (-not $cannot) { $cannot = & $phrase 'That cannot be true.' }
if ($yes) { $categories['YesShort'] = $yes; $categories['Yes'] = "$yes {0}." }
if ($no) { $categories['NoShort'] = $no; $categories['No'] = $no }
if ($unknown) { $categories['Unknown'] = $unknown; $categories['WhoUnknown'] = $unknown; $dialogue['Say']['NotKnown'] = $unknown }
if ($understood) { $dialogue['Say']['Noted'] = "$understood {0}"; $dialogue['Say']['NotedHere'] = "$understood {0}" }
if ($cannot) { $categories['Clash'] = $cannot; $categories['Contradiction'] = $cannot }
# (what it says when it forgets a thing told, before it: the sentence the language says for "I forgot it.")
$forgot = & $phrase 'I forgot it.'
if ($forgot) { $categories['Forgot'] = $forgot }
# (what was told is said back in the user's own words, as they were written: no marks of quotation, which differ
# from one language to another)
$dialogue['Say']['Quote'] = '{0}'
$dialogue['Say']['Quoted'] = '{0}.'
# The words that take back what was told: the language's "No", what it says for "I was wrong.", and the words it
# opens its sentences with where English opens them with "Actually" (at most three words, met at least three times
# there, and at least as often as the root of how many sentences they open; at most two), with or without a comma
# after them ("Eigentlich ist Rex eine Katze", "In realta, Rex e un gatto"). These last open a sentence that takes
# back what was told even with no comma after them (Actually)
$actually = @([LambekDialogueWords]::Openings($englishSide, $otherSide, 'actually', 3, 3, 2))
$wrong = & $phrase 'I was wrong.'
$taking = @(@($no) + @($wrong) | Where-Object { $_ } | ForEach-Object { ($_ -replace '[\p{P}]', '').Trim().ToLowerInvariant() })
$taking += $actually
$categories['Corrections'] = [string[]] @($taking | Where-Object { $_ } | Sort-Object -Unique)
$categories['Actually'] = [string[]] @($actually | Where-Object { $_ } | Sort-Object -Unique)
# (a "why?" alone asks what the answer just given rests on)
if ($why) { $dialogue['General']['WhyAlone'] = [string[]] @(& $plain @($why -replace '[\p{P}]', '')) }
$categories['YesWords'] = & $plain @($yes -replace '[\p{P}]', '')
$categories['NoWords'] = & $plain @($no -replace '[\p{P}]', '')

# How it says that one is of a kind: the copula for one, as the language says it after a name where English says
# "<name> is"
$after = @{}
for ($i = 0; $i -lt $englishSide.Length -and $i -lt $otherSide.Length; $i++) {
    $found = [regex]::Match($englishSide[$i].Trim(), '^(?<name>\p{Lu}\p{Ll}+) is (?:a|an) \p{Ll}+\.$')
    if (-not $found.Success) { continue }
    $words = @($otherSide[$i].Trim() -split '\s+')
    if ($words.Count -lt 3 -or $words[0] -cne $found.Groups['name'].Value) { continue }
    $form = $words[1].ToLowerInvariant()
    $after[$form] = 1 + $(if ($after.ContainsKey($form)) { $after[$form] } else { 0 })
}
$is = @($after.GetEnumerator() | Where-Object { $model.LemmaFor($_.Key, @($model.Tags[$_.Key])[0]) -in $copulas } | Sort-Object { -$_.Value }, { $_.Key } | Select-Object -First 1)
if ($is.Count -gt 0) {
    $categories['Sentences']['is'] = "{0} $($is[0].Key) {1}"
    $categories['VerbForms'] = [ordered]@{ one = 'P3s'; speaker = 'P1s'; many = 'P3p' }
    $categories['Sentences']['does'] = '{0} {1}{2}'
}

$learned = [ordered]@{
    Format   = 'lambek-dialogue-1'
    Language = $Language
    Source   = "small words from the forms model of $Language and the sentences of $(Split-Path -Path $Other -Leaf); whose from $(@($treebanks | ForEach-Object { Split-Path -Path $_ -Leaf }) -join ', '); answers from $(Split-Path -Path $English -Leaf) and $(Split-Path -Path $Other -Leaf)"
    Dialogue = $dialogue
}
$full = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutFile)
New-Item -ItemType Directory -Path (Split-Path -Path $full -Parent) -Force | Out-Null
[IO.File]::WriteAllText($full, ($learned | ConvertTo-Json -Depth 20) + "`n", [Text.UTF8Encoding]::new($false))
Write-Host "Written $full"
Write-Host "  articles $($categories['Articles'] -join ' ') | of $($categories['Of'] -join ' ') | speaker $($categories['Speaker'] -join ' ')"
Write-Host "  yes '$yes', no '$no', unknown '$unknown', understood '$understood', is '$($categories['Sentences']['is'])'"
