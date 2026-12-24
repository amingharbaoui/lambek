#Requires -Version 7.6
<#
.SYNOPSIS
    Lambek against Lambek: finds the sentences Lambek reads in two ways, with no answer written by hand.
.DESCRIPTION
    Two checks, on the examples of the Windows pages of tldr-pages (CC BY 4.0) in the seven languages of Lambek,
    taken by tools/Get-LambekPhrasings.ps1 at its commit. The examples of the test split of bench/phrasings.json are
    never read (all translations of an example are in the same split).

    - Same example, two languages: each example is read in every language it was translated into. When the English
      example and its translation do not give the same action, one of the two readings is wrong (or both).
    - The loop: each plan of an action is said by Lambek in each language (the sentence of the action, as its answers
      say it) and read back. When it does not give the same action and the same values, Lambek cannot read its own
      sentence in that language.

    Neither check says which reading is right: they point at the sentences to look at, by family. Each sentence is
    read alone, as one conversation, with nothing told before. The readings are written one file per language in
    the output folder (a language already read is kept, so the tool can go on after a stop), then the report.
.EXAMPLE
    ./tools/Measure-LambekLoop.ps1
.EXAMPLE
    ./tools/Measure-LambekLoop.ps1 -Language es, nl -Force
#>
param(
    # The folder tools/Get-LambekPhrasings.ps1 takes the sources into (outside the repository)
    [string] $Path = (Join-Path $PSScriptRoot '../../lambek-corpus'),

    # Where the readings and the report are written (outside the repository)
    [string] $Out = (Join-Path $PSScriptRoot '../../lambek-corpus/loop'),

    [ValidateSet('en', 'fr', 'de', 'es', 'it', 'nl', 'pt')]
    [string[]] $Language = @('en', 'fr', 'de', 'es', 'it', 'nl', 'pt'),

    # Read again the languages already read
    [switch] $Force,

    # How many examples of each family the report shows
    [int] $Examples = 5
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Resolve-Path (Join-Path $PSScriptRoot '..')
$manifest = Get-Content -LiteralPath (Join-Path $root 'tools/phrasings.json') -Raw | ConvertFrom-Json
$source = @($manifest.Sources | Where-Object Kind -EQ 'tldr')[0]
$tldr = Join-Path $Path $source.Folder
if (-not (Test-Path -LiteralPath (Join-Path $tldr "pages/$($source.Platform)"))) {
    throw "tldr-pages is not in ${tldr}: take it first with tools/Get-LambekPhrasings.ps1."
}
$head = (git -C $tldr rev-parse HEAD).Trim()
if ($head -ne $source.Commit) { throw "tldr-pages is at $head, not at the commit of tools/phrasings.json ($($source.Commit))." }
New-Item -ItemType Directory -Path $Out -Force | Out-Null

# The examples of the test split, by page and command line: never read
$bench = Get-Content -LiteralPath (Join-Path $root 'bench/phrasings.json') -Raw | ConvertFrom-Json
$test = [System.Collections.Generic.HashSet[string]]::new()
foreach ($case in $bench.Cases) {
    if ($case.Split -eq 'test' -and $case.PSObject.Properties['Source'] -and $case.Source.PSObject.Properties['Key']) {
        [void] $test.Add("$([IO.Path]::GetFileNameWithoutExtension($case.Source.Page))|$($case.Source.Key)")
    }
}

# The examples of a page: what is said, and its command line made a key (its values left out, counted on the page),
# the same in every language the page was translated into
function Get-PageExample {
    param([string] $File)
    $lines = @(Get-Content -LiteralPath $File -Encoding utf8)
    $count = @{}
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -notmatch '^- (.+)$') { continue }
        $said = $Matches[1]
        $code = $null
        for ($j = $i + 1; $j -lt $lines.Count; $j++) {
            if ($lines[$j] -match '^`(.+)`$') { $code = $Matches[1]; break }
            if ($lines[$j] -match '^- ') { break }
        }
        if (-not $code) { continue }
        $shape = [regex]::Replace($code, '\{\{.*?\}\}', '{{}}')
        $count[$shape] = 1 + $(if ($count.ContainsKey($shape)) { $count[$shape] } else { 0 })
        [pscustomobject]@{ Key = "$shape#$($count[$shape])"; Text = $said.TrimEnd(':').Replace('`', '').Trim() }
    }
}

$env:LAMBEK_DATA = Join-Path ([IO.Path]::GetTempPath()) "lambek-loop-$PID"
$env:LAMBEK_OFFLINE = '1'
$env:LAMBEK_ACCESS = 'open'
Import-Module (Join-Path $root 'engine/Lambek/Lambek.psd1') -Force
'files', 'code', 'audit', 'system' | ForEach-Object { Import-LambekPack -Path (Join-Path $root "dsl/$_") | Out-Null }
$module = Get-Module Lambek

# One sentence, alone: nothing told before is in it
$alone = {
    $script:Told = $null; $script:Board = $null; $script:ToldJournal = [System.Collections.Generic.List[object]]::new()
    $script:CategoryPending = $null; $script:LastProofs = $null; $script:ProblemStores = $null; $script:SpeechFrames = $null
    $script:SpeechCapture = $null; $script:SpeechRecent = @{}; $script:SpeechTurn = 0
    $script:HostState = @{ Plans = [ordered]@{}; Simulations = @{}; Approvals = @{} }
}

# The sentence of a step in a language, read back with each way of quoting its values
$sayAndRead = {
    param($Step, $Target)
    $action = (Get-LambekAction -Id $Step.Action).Action
    $own = $action.ContainsKey('Say') -and $action.Say.ContainsKey($Target)
    $template = if ($action.ContainsKey('Say')) { if ($own) { $action.Say[$Target] } else { $action.Say['en'] } } else { @() }
    $units = (Get-LambekLexicon -Language $Target).Answer.Units
    $values = [ordered]@{}
    foreach ($name in $Step.Parameters.Keys) {
        $value = $Step.Parameters[$name]
        if ($value -is [string] -and $units.ContainsKey($value)) { $values[$name] = $value; continue }
        $values[$name] = ConvertTo-LambekLocalValue -Action $action -Name $name -Value $value -Language $Target
    }
    $plain = @($action.Parameters | Where-Object { $_.ContainsKey('Words') } | ForEach-Object { $_.Name })
    $tries = foreach ($quote in 'None', 'Needed', 'All') {
        $sentence = ConvertTo-LambekSentence -Template $template -Parameters $values -Units $units -Quote $quote -Plain $plain
        $sentence = ConvertTo-LambekSpoken -Text $sentence -Language $Target
        $card = ConvertTo-LambekRequest -Text $sentence -Language $Target | Resolve-LambekIntent
        [pscustomobject]@{ Sentence = $sentence; Differ = (Test-LambekRoundTrip -Step $Step -Sentence $sentence -Language $Target); Back = $card.Action }
    }
    $ok = @($tries | Where-Object { $null -ne $_.Differ -and @($_.Differ).Count -eq 0 }).Count -gt 0
    [pscustomobject]@{ Own = $own; Ok = $ok; Sentence = $tries[0].Sentence; Back = $tries[0].Back; Differ = @($tries[0].Differ) }
}

$folders = @{ en = @('pages'); fr = @('pages.fr'); de = @('pages.de'); es = @('pages.es'); it = @('pages.it'); nl = @('pages.nl'); pt = @('pages.pt_BR', 'pages.pt_PT') }
foreach ($l in $Language) {
    $file = Join-Path $Out "$l.jsonl"
    if ((Test-Path -LiteralPath $file) -and -not $Force) { continue }
    $rows = [System.Collections.Generic.List[string]]::new()
    foreach ($folder in $folders[$l]) {
        $dir = Join-Path $tldr "$folder/$($source.Platform)"
        if (-not (Test-Path -LiteralPath $dir)) { continue }
        foreach ($page in Get-ChildItem -LiteralPath $dir -Filter '*.md' | Sort-Object Name) {
            foreach ($example in (Get-PageExample -File $page.FullName)) {
                if ($test.Contains("$($page.BaseName)|$($example.Key)")) { continue }
                & $module $alone
                $plan = New-LambekPlan -Text $example.Text
                $steps = @($plan.Steps | Where-Object { $_.Action })
                $row = [ordered]@{
                    Language = $l; Page = $page.BaseName; Key = $example.Key; Text = $example.Text
                    Statuses = @($plan.Steps | ForEach-Object { "$($_.Status)" }); Actions = @($steps | ForEach-Object Action)
                    Parameters = $null; Loop = @()
                }
                if ($steps.Count -eq 1) {
                    $row.Parameters = $steps[0].Parameters
                    $row.Loop = @(foreach ($target in 'en', 'fr', 'de', 'es', 'it', 'nl', 'pt') {
                            $said = & $module $sayAndRead $steps[0] $target
                            [ordered]@{ To = $target; Own = $said.Own; Ok = $said.Ok; Sentence = $said.Sentence; Back = $said.Back; Differ = $said.Differ }
                        })
                }
                $rows.Add((ConvertTo-Json -InputObject $row -Compress -Depth 6))
            }
        }
    }
    [IO.File]::WriteAllLines($file, $rows, [Text.UTF8Encoding]::new($false))
    Write-Information "${l}: $($rows.Count) examples read" -InformationAction Continue
}

# The report
$all = foreach ($l in 'en', 'fr', 'de', 'es', 'it', 'nl', 'pt') {
    $file = Join-Path $Out "$l.jsonl"
    if (Test-Path -LiteralPath $file) { Get-Content -LiteralPath $file -Encoding utf8 | Where-Object { $_ } | ConvertFrom-Json }
}
$byExample = @{}
foreach ($row in $all) {
    $key = "$($row.Page)|$($row.Key)"
    if (-not $byExample.ContainsKey($key)) { $byExample[$key] = @{} }
    $byExample[$key][$row.Language] = $row
}
$first = { param($Row) if (@($Row.Actions).Count -gt 0) { @($Row.Actions)[0] } else { '-' } }
$pairs = [System.Collections.Generic.List[object]]::new()
foreach ($example in $byExample.Values) {
    if (-not $example.ContainsKey('en')) { continue }
    $english = & $first $example['en']
    foreach ($l in @($example.Keys | Where-Object { $_ -ne 'en' })) {
        $theirs = & $first $example[$l]
        $kind = if ($theirs -eq $english) { 'same' } elseif ($english -eq '-') { 'only this language acts' } elseif ($theirs -eq '-') { 'only English acts' } else { 'both act, not the same' }
        $pairs.Add([pscustomobject]@{ Language = $l; Kind = $kind; English = $english; Theirs = $theirs; EnglishText = $example['en'].Text; Text = $example[$l].Text
                Ready = @($example[$l].Statuses) -contains 'Ready'; Word = "$(@("$($example[$l].Text)".Split(' '))[0])".ToLowerInvariant() })
    }
}

''
'Same example, English and its translation:'
foreach ($group in ($pairs | Group-Object Language | Sort-Object Name)) {
    $counts = ($group.Group | Group-Object Kind | Sort-Object Name | ForEach-Object { "$($_.Name) $($_.Count)" }) -join ', '
    "  $($group.Name): $counts"
}
''
'Families where only the translation acts (language, first word, action):'
foreach ($family in ($pairs | Where-Object Kind -EQ 'only this language acts' | Group-Object { "$($_.Language) $($_.Word) -> $($_.Theirs)" } | Sort-Object Count -Descending | Select-Object -First 15)) {
    "  $($family.Count)  $($family.Name)"
    foreach ($case in ($family.Group | Select-Object -First $Examples)) { "        $($case.Text)  [en: $($case.EnglishText)]$(if ($case.Ready) { ' READY' })" }
}
''
'Both act, not the same:'
foreach ($case in ($pairs | Where-Object Kind -EQ 'both act, not the same')) { "  $($case.Language): $($case.English) / $($case.Theirs)  $($case.Text)  [en: $($case.EnglishText)]" }
''
'The loop (a plan said in each language and read back):'
$loops = @(foreach ($row in $all) { foreach ($said in @($row.Loop)) { [pscustomobject]@{ From = $row.Language; Text = $row.Text; Action = @($row.Actions)[0]; Said = $said } } })
foreach ($group in ($loops | Group-Object { $_.Said.To } | Sort-Object Name)) {
    "  $($group.Name): $(@($group.Group | Where-Object { $_.Said.Ok }).Count) of $($group.Count) come back"
}
$failed = @($loops | Where-Object { -not $_.Said.Ok } | ForEach-Object {
        $family = if (-not $_.Said.Own) { 'no sentence in this language' } elseif ($_.Said.Back -ne $_.Action) { "read back as $(if ($_.Said.Back) { $_.Said.Back } else { 'nothing' })" } else { "values not given back: $(@($_.Said.Differ) -join ', ')" }
        $_ | Add-Member -NotePropertyName Family -NotePropertyValue "$($_.Action): $family" -PassThru
    })
foreach ($family in ($failed | Group-Object Family | Sort-Object Count -Descending | Select-Object -First 15)) {
    "  $($family.Count)  $($family.Name)"
    foreach ($case in ($family.Group | Select-Object -First ([math]::Min(2, $Examples)))) { "        $($case.Said.To): ""$($case.Said.Sentence)"" for ""$($case.Text)""" }
}
