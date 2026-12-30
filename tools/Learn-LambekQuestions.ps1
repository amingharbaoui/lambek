#Requires -Version 7.6
<#
.SYNOPSIS
    Lambek learns to read questions about the world: the pregroup type and the meaning of each word, from questions and
    their answers alone: engine/Lambek/Data/Knowledge/<language>.questions. Nothing is written by hand for a language.
.DESCRIPTION
    A question is read when it reduces to s. For each question of Mintaka's train file and its known answer, the learner
    (LambekQuestionLearner, engine/Lambek/Native/Questions.cs) looks for the ways its facts lead from the things named to
    that answer, finds which word goes with which relation over all the questions, then which types reduce the questions
    to s with the right answer. Then the strict reader answers the same questions, and a meaning that is wrong more than
    once in ten, or right less than three times, goes out, until nothing moves.
    The names Wikidata gives its properties are tried as meanings too, when they come down to one word of the language.
    What Lambek read of Wikidata is a slice: the first film it knows of a director is not always the first. The languages
    say together which orders hold (tools/questions.json, written with -Order for each language): right at least thirty
    times and wrong at most once in fifty, or nothing is put in order.
    The questions of bench/mintaka.json and bench/real.json are never read. With -HeldOut, one question in five is kept
    apart (by the hash of its id) and answered at the end: that measures the method, and nothing is written.
.EXAMPLE
    ./tools/Learn-LambekQuestions.ps1 -Language fr -Mintaka ../lambek-corpus/mintaka/mintaka_train.json
.EXAMPLE
    ./tools/Learn-LambekQuestions.ps1 -Language fr -Mintaka ../lambek-corpus/mintaka/mintaka_train.json -HeldOut
#>
param(
    [Parameter(Mandatory)]
    [ValidateSet('en', 'fr', 'de', 'es', 'it', 'pt')]
    [string] $Language,

    # The train file of tools/mintaka.json (outside the repository)
    [Parameter(Mandatory)]
    [string] $Mintaka,

    [switch] $HeldOut,

    # Counts how often each order is right and wrong in this language, into tools/questions.json; learns nothing else
    [switch] $Order,

    [string] $OutFile = (Join-Path $PSScriptRoot "../engine/Lambek/Data/Knowledge/$Language.questions")
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Import-Module (Join-Path $root 'engine/Lambek/Lambek.psd1') -Force

$source = @((Get-Content -LiteralPath (Join-Path $PSScriptRoot 'mintaka.json') -Raw | ConvertFrom-Json).Sources | Where-Object Name -EQ 'mintaka-train')[0]
$hash = (Get-FileHash -LiteralPath $Mintaka -Algorithm SHA256).Hash.ToLowerInvariant()
if ($hash -ne $source.Sha256) { throw "$Mintaka is not the file of tools/mintaka.json ($($source.Sha256))." }
$bench = [Collections.Generic.HashSet[string]]::new()
foreach ($name in 'mintaka', 'real') {
    foreach ($case in (Get-Content -LiteralPath (Join-Path $root "bench/$name.json") -Raw | ConvertFrom-Json).Cases) {
        if ($case.Source.PSObject.Properties['Id']) { [void] $bench.Add("$($case.Source.Id)") }
    }
}

# The questions in the language, with what their answer is: things (n), a day (t), a number (c), yes or no (b)
$document = [Text.Json.JsonDocument]::Parse([IO.File]::ReadAllText((Resolve-Path -LiteralPath $Mintaka).ProviderPath))
$common = [Collections.Generic.Dictionary[string, int]]::new()
$questions = foreach ($entry in $document.RootElement.EnumerateArray()) {
    $id = $entry.GetProperty('id').GetString()
    if ($bench.Contains($id)) { continue }
    $text = $null
    if ($Language -eq 'en') { $text = $entry.GetProperty('question').GetString() }
    else {
        $said = [Text.Json.JsonElement]::new()
        if ($entry.GetProperty('translations').TryGetProperty($Language, [ref] $said)) { $text = $said.GetString() }
    }
    if (-not $text) { continue }
    # (the words written without a capital, and in how many places: such a word alone is no name)
    foreach ($word in [regex]::Matches($text, '[^\W_]+')) {
        if (-not [char]::IsLower($word.Value[0])) { continue }
        $plain = [LambekFacts]::Plain($word.Value)
        if ($plain) { $common[$plain] = 1 + $(if ($common.ContainsKey($plain)) { $common[$plain] } else { 0 }) }
    }
    $answer = $entry.GetProperty('answer')
    $values = $answer.GetProperty('answer')
    $kind = $answer.GetProperty('answerType').GetString()
    $type = $(if ($kind -eq 'boolean') { 'b' } else { ' ' })
    $right = @()
    if ($values.ValueKind -eq 'Array' -and $values.GetArrayLength() -gt 0) {
        switch ($kind) {
            'entity' { $type = 'n'; $right = @($values.EnumerateArray() | ForEach-Object { $_.GetProperty('name').GetString() } | Select-Object -Unique) }
            'date' { $type = 't'; $right = @("$($values[0])") }
            'numerical' { $type = 'c'; $right = @("$($values[0])") }
        }
    }
    [pscustomobject]@{ Id = $id; Text = $text; Type = $type; Answer = $right }
}

& (Get-Module Lambek) {
    param($Language, $Questions, $Common, $HeldOut, $OutFile, $Hash, $Order, $Orders)
    $facts = Get-LambekFactBase -Language $Language
    $relations = [string[]] @($facts.Relations())
    $world = [LambekWorld]::new($facts, $relations)
    $forms = Get-LambekFormModel -Language $Language
    $learned = [Collections.Generic.List[LambekQuestionExample]]::new()
    $apart = [Collections.Generic.List[LambekQuestionExample]]::new()
    $sha = [Security.Cryptography.SHA256]::Create()
    foreach ($question in $Questions) {
        $example = [LambekQuestionExample]::new()
        $example.Id = $question.Id
        $example.Text = $question.Text
        $example.Type = [char] $question.Type
        $example.Answer = [string[]] @($question.Answer)
        $example.Parts = [LambekQuestions]::Split($question.Text, $forms, $world, $Common)
        $number = [bigint]::Parse('0' + [Convert]::ToHexString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($question.Id))), 'AllowHexSpecifier')
        if ($HeldOut -and $number % 5 -eq 0) { $apart.Add($example) } else { $learned.Add($example) }
    }
    $learner = [LambekQuestionLearner]::new($world, $learned.ToArray())

    # The names of the properties that come down to one word of the language, as its forms read them ("directed by": direct)
    $names = @{}
    foreach ($name in Get-LambekPropertyName -Language $Language) {
        $meaning = $(if ($name.Property -in $relations) { "+$($name.Property)" } elseif ($name.Property -in 'P569', 'P570', 'P571', 'P577') { "t:$($name.Property)" } else { continue })
        $read = @($forms.ReadText($name.Name) | Where-Object { "$($_.Upos)" -notin 'ADP', 'DET', 'AUX', 'PART', 'PUNCT', 'PRON', 'SCONJ', 'CCONJ' })
        if ($read.Count -ne 1) { continue }
        foreach ($word in @([LambekFacts]::Plain("$($read[0].Lemma)"), [LambekFacts]::Plain("$($read[0].Form)") | Select-Object -Unique)) {
            if ($word.Length -lt 3 -or $word -match ' ') { continue }
            if (-not $names[$word]) { $names[$word] = [Collections.Generic.SortedSet[string]]::new([StringComparer]::Ordinal) }
            [void] $names[$word].Add($meaning)
        }
    }
    foreach ($word in $names.Keys) { $learner.Named[$word] = [string[]] @($names[$word]) }

    $manifest = Get-Content -LiteralPath $Orders -Raw | ConvertFrom-Json -AsHashtable
    if (-not $Order) {
        $learner.Allowed = [string[]] @($manifest.Orders.Values | ForEach-Object Keys | Sort-Object -Unique | Where-Object {
                $name = $_
                $right = ($manifest.Orders.Values | Where-Object { $_.Contains($name) } | ForEach-Object { $_[$name][0] } | Measure-Object -Sum).Sum
                $wrong = ($manifest.Orders.Values | Where-Object { $_.Contains($name) } | ForEach-Object { $_[$name][1] } | Measure-Object -Sum).Sum
                $right -ge $manifest.Least -and $wrong * 50 -le $right + $wrong
            })
        Write-Information "orders that hold: $($learner.Allowed -join ' ')" -InformationAction Continue
    }
    $reader = $learner.Learn($Language, $Common)
    $learner.Log | ForEach-Object { Write-Information $_ -InformationAction Continue }
    if ($Order) {
        $counts = [ordered]@{}
        foreach ($name in $learner.Ordered.Keys | Sort-Object) { $counts[$name] = @($learner.Ordered[$name]) }
        $manifest.Orders[$Language] = $counts
        $all = [ordered]@{}
        foreach ($known in $manifest.Orders.Keys | Sort-Object) { $all[$known] = $manifest.Orders[$known] }
        [IO.File]::WriteAllText($Orders, ((([ordered]@{ Description = $manifest.Description; Least = $manifest.Least; Orders = $all } | ConvertTo-Json -Depth 5) -replace "`r", '') + "`n"), [Text.UTF8Encoding]::new($false))
        return
    }
    if ($HeldOut) {
        foreach ($example in $apart) {
            $reading = $reader.Read($world, $example.Parts)
            if (-not $reading) { continue }
            $said = $(if ($reading.Answer.Type -eq 'n') { @($reading.Answer.Things | ForEach-Object { $world.Label($_, $Language) }) -join ', ' } else { $reading.Answer.Said })
            $right = $(if ($example.Type -eq 'n') { @($example.Answer | ForEach-Object { $world.Label($_, $Language) }) -join ', ' } else { "$($example.Answer)" })
            [pscustomobject]@{ Right = $example.Same($reading.Answer); Question = $example.Text; Said = $said; Answer = $right; Types = $reading.Types -join ' ' }
        }
        Write-Information "$($apart.Count) questions kept apart" -InformationAction Continue
        return
    }
    $out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutFile)
    $writer = [IO.StreamWriter]::new($out, $false, [Text.UTF8Encoding]::new($false))
    $writer.NewLine = "`n"
    try {
        $writer.WriteLine("# lambek-questions 1`tMintaka train (CC BY 4.0, Amazon, sha256 $Hash) and Wikidata $($facts.Day) (CC0)")
        foreach ($line in $reader.Lines()) { $writer.WriteLine($line) }
    }
    finally { $writer.Dispose() }
    Write-Information "$($reader.Entries.Count) words with a meaning, $($reader.Silent.Count) that say nothing, written to $out" -InformationAction Continue
} $Language $questions $common $HeldOut $OutFile $hash $Order (Join-Path $PSScriptRoot 'questions.json')
