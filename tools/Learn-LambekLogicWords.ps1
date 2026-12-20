#Requires -Version 7.6
<#
.SYNOPSIS
    Lambek learns the words of logic of a language (the words that say "every one", "at least one", "none", the words
    that say not and those that ask which one) from sentences translated from and to English and from its treebanks,
    never from a list written by hand: engine/Lambek/Data/Forms/<language>.logic.
.DESCRIPTION
    The English side says the kind: the treebank of English (UD English-EWT) tags "all", "every", "each" PronType=Tot,
    "some" PronType=Ind, "no" PronType=Neg, and the forms model of English reads them so in context. The copulas, the
    verbs that only join ("est" of "Tom est un chat"), are the lemmas the treebanks of the language tag cop. Both sides of every
    pair are read by the forms models of their languages; a lemma of the other language is a word of that kind when it is
    met as a determiner or a pronoun in at least -Least pairs with that kind on the English side, and with it in most of
    the pairs where it is met (Native/Logic.cs). For English itself, the words are those its treebank tags so.

    The words that say not: a word of the other language read as a word of grammar in nine of ten of the pairs it is
    met in, and met with a denied English side ("not", "never", "nothing": Polarity=Neg or PronType=Neg) in two thirds
    of the pairs where no word already taken is (LambekLogicWords.Denials). For English, the words of its treebank as
    Lambek cuts them ("don't" is "don" and "t"), those met inside a word tagged so in two thirds of the times they are
    met. The words that ask which one: those the treebanks of the language tag as a determiner that asks.

    The words that say a doubt ("peut-etre", "vielleicht") and those that leave something out ("sauf", "ohne"): no
    treebank tags them, so a few English words say them (-Doubt, -Except, the only words written); a word of the other
    language, or two or three one after the other ("tal vez", "a lo mejor"), read as a word of grammar, is one of them
    when it is at least half as tied to one of those English words as the word most tied to it (Dice), met with it in at
    least -Least pairs and in a tenth of its own (LambekLogicWords.Anchored). "besides" is
    no anchor: it mostly says "moreover"; nor "apart", which also says "tell apart" (Italian "a distinguere").

    The pairs: Tatoeba, release v2023-04-12 of OPUS (CC BY 2.0 FR), in Moses format, one sentence a line on each side:
      https://object.pouta.csc.fi/OPUS-Tatoeba/v2023-04-12/moses/en-fr.txt.zip (de-en, en-es, en-it, en-nl, en-pt)
.EXAMPLE
    ./tools/Learn-LambekLogicWords.ps1 -Language fr -English ../tatoeba/Tatoeba.en-fr.en -Other ../tatoeba/Tatoeba.en-fr.fr -Treebank ./ud/fr_gsd-ud-train.conllu
.EXAMPLE
    ./tools/Learn-LambekLogicWords.ps1 -Language en -Treebank ./ud/en_ewt-ud-train.conllu
#>
param(
    [Parameter(Mandatory)]
    [string] $Language,

    # The English side and the side of the language, one sentence a line, the same line for the same pair
    [string] $English,
    [string] $Other,

    # Treebanks of the language (CoNLL-U), for its copulas, the lemmas they tag with the relation cop, and for the
    # article a negation puts before what is done to ("n'a pas de poils")
    [Parameter(Mandatory)]
    [string[]] $Treebank,

    # The English words that say a doubt and those that leave something out: the only words written, once, for English;
    # the words of the other languages that say the same are learned from the pairs (no treebank tags a doubt)
    [string[]] $Doubt = @('maybe', 'perhaps', 'probably', 'possibly'),
    [string[]] $Except = @('except', 'excluding', 'without'),

    # The least pairs a word must be met in with its kind
    [int] $Least = 20,

    # Longer sentences are left out: in a short one, a word of logic on one side is the one on the other
    [int] $Longest = 12,

    [string] $OutFile = (Join-Path $PSScriptRoot "../engine/Lambek/Data/Forms/$Language.logic")
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '../engine/Lambek/Lambek.psd1') -Force
function Get-LambekForms {
    param([string] $Name)
    [LambekForms]::Load([IO.Path]::GetFullPath((Join-Path $PSScriptRoot "../engine/Lambek/Data/Forms/$Name.forms.gz")))
}
$englishForms = Get-LambekForms -Name 'en'
$out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutFile)
if ($Language -eq 'en') {
    $words = [LambekLogicWords]::FromTags($englishForms)
    $source = 'UD English-EWT 2.18 (CC BY-SA 4.0), as its annotators tagged the words'
}
else {
    if (-not $English -or -not $Other) { throw 'Give the English side and the side of the language (-English, -Other).' }
    $model = Get-LambekForms -Name $Language
    $first = [IO.File]::ReadAllLines((Resolve-Path -LiteralPath $English).Path)
    $second = [IO.File]::ReadAllLines((Resolve-Path -LiteralPath $Other).Path)
    if ($first.Count -ne $second.Count) { throw "The two sides do not have as many lines ($($first.Count), $($second.Count))." }
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $pairs = [LambekLogicWords]::Read($englishForms, $model, $first, $second, $Longest)
    $words = [LambekLogicWords]::Learn($model, $pairs, $Least)
    $hashes = @($English, $Other | ForEach-Object { "$(Split-Path $_ -Leaf) $((Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash.ToLowerInvariant())" })
    $source = "Tatoeba v2023-04-12, OPUS (CC BY 2.0 FR), $($first.Count) pairs, least $Least, longest $Longest; $($hashes -join '; ')"
    Write-Host "Read $($first.Count) pairs ($([math]::Round($clock.Elapsed.TotalSeconds))s)."
}
$treebanks = @($Treebank | ForEach-Object { (Resolve-Path -LiteralPath $_).Path })
if ($Language -eq 'en') {
    # (every word of the text of a sentence of the treebank, as Lambek cuts it, and whether it holds a word tagged not)
    $denied = [System.Collections.Generic.List[bool]]::new()
    $cut = [System.Collections.Generic.List[string[]]]::new()
    $cuts = @{}
    foreach ($path in $treebanks) {
        $text = $null
        $tokens = [System.Collections.Generic.List[object]]::new()
        foreach ($line in @([IO.File]::ReadLines($path)) + '') {
            if ($line.StartsWith('# text = ')) { $text = $line.Substring(9); continue }
            if ($line.Length -gt 0 -and $line[0] -ne '#') {
                $fields = $line.Split([char] 9)
                if ($fields[0] -notmatch '[.]') { $tokens.Add($fields) }
                continue
            }
            if ($line.Length -gt 0 -or -not $text) { continue }
            # (the words of the text in order: a range written once, "don't", holds the words it is made of)
            $at = 0
            $spans = foreach ($fields in $tokens) {
                if ($fields[0] -match '^(\d+)-(\d+)$') { $range = @([int] $Matches[1], [int] $Matches[2]); $start = $text.IndexOf($fields[1], $at, [StringComparison]::Ordinal); if ($start -ge 0) { $at = $start + $fields[1].Length; [pscustomobject]@{ Start = $start; End = $at; From = $range[0]; To = $range[1] } }; continue }
                if ($range -and [int] $fields[0] -le $range[1]) { continue }
                $start = $text.IndexOf($fields[1], $at, [StringComparison]::Ordinal)
                if ($start -lt 0) { continue }
                $at = $start + $fields[1].Length
                [pscustomobject]@{ Start = $start; End = $at; From = [int] $fields[0]; To = [int] $fields[0] }
            }
            $range = $null
            $not = @($tokens | Where-Object { $_[0] -match '^\d+$' -and ("|$($_[5])|" -match '\|(Polarity|PronType)=Neg\|') } | ForEach-Object { [int] $_[0] })
            foreach ($match in [regex]::Matches($text, '\S+')) {
                $inside = @($spans | Where-Object { $_.Start -lt ($match.Index + $match.Length) -and $_.End -gt $match.Index })
                $isNot = @($inside | Where-Object { $span = $_; @($not | Where-Object { $_ -ge $span.From -and $_ -le $span.To }).Count -gt 0 }).Count -gt 0
                if (-not $cuts.ContainsKey($match.Value)) { $cuts[$match.Value] = [string[]] @(& (Get-Module Lambek) { param($Word) (Get-LambekToken -Text (ConvertTo-LambekNormalizedText -Text $Word)).Tokens } $match.Value | Select-Object -Unique) }
                $pieces = $cuts[$match.Value]
                if ($pieces.Count -eq 0) { continue }
                $denied.Add($isNot); $cut.Add($pieces)
            }
            $text = $null; $tokens.Clear()
        }
    }
    $denials = [LambekLogicWords]::Denials($denied, $cut, $null, $Least, $false)
    $askers = [LambekLogicWords]::Askers($englishForms)
    $anchored = @($Doubt | ForEach-Object { [LambekLogicWord] @{ Kind = 'doubt'; Word = $_; Together = 0; Seen = 0 } }) +
        @($Except | ForEach-Object { [LambekLogicWord] @{ Kind = 'except'; Word = $_; Together = 0; Seen = 0 } })
}
else {
    $denials = [LambekLogicWords]::Denials($pairs, $Least)
    $askers = [LambekLogicWords]::Askers($model)
    $anchored = @([LambekLogicWords]::Anchored($pairs, 'doubt', [string[]] $Doubt, $Least)) + @([LambekLogicWords]::Anchored($pairs, 'except', [string[]] $Except, $Least))
}
$words = [LambekLogicWord[]] @(@($words) + @($denials) + @($askers) + @($anchored))
$copulas = [LambekLogicWords]::Copulas([string[]] $treebanks)
$negated = [LambekLogicWords]::Negated([string[]] $treebanks, $Least)
$words = [LambekLogicWord[]] @(@($words) + @($copulas) + @($negated))
$source += "; copulas and the article of a negation of $(@($treebanks | ForEach-Object { "$(Split-Path $_ -Leaf) $((Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash.ToLowerInvariant())" }) -join ', ')"
[LambekLogicWords]::Write($out, $source, $words)
foreach ($group in @($words | Group-Object Kind)) { Write-Host ("  {0,-5} {1}" -f $group.Name, (@($group.Group | Sort-Object { - $_.Together } | ForEach-Object { "$($_.Word) ($($_.Together)/$($_.Seen))" }) -join ', ')) }
