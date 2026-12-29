#Requires -Version 7.6
<#
.SYNOPSIS
    What the judges of a step see: every turn of the calibration splits of the benches of messages, with its outcome,
    for Lambek as it is in a folder (the repository, or the copy where a step was tried).
.DESCRIPTION
    Run by tools/Test-LambekStep.ps1, once before a step and once after it, each in a process of its own. Only the
    calibration splits are run: the test splits stay frozen. Nothing learned on this machine is used (a data folder
    of its own), Wikidata is never asked, and every folder is open, as for ./build.ps1 -Task Benchmark.

    The turned requests that must not act (tools/Measure-LambekContrast.ps1 of the same folder) are run after them.
    With -Word, only the conversations and the requests that say one of these words are run: all that a word learned
    can change by itself, in a few seconds instead of an hour.
.EXAMPLE
    ./tools/Measure-LambekStep.ps1 -Root . -OutFile /tmp/before.json
#>
param(
    # The folder of the Lambek measured (engine, dsl and bench inside)
    [Parameter(Mandatory)]
    [string] $Root,

    [Parameter(Mandatory)]
    [string] $OutFile,

    # The benches whose calibration splits are run
    [string[]] $Bench = @('bench/messages.json', 'bench/real.json', 'bench/reasoning.json', 'bench/mintaka.json', 'bench/hunt.json', 'bench/phrasings.json'),

    # Only what says one of these words (a file of them, one a line)
    [string] $WordFile
)

$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path -LiteralPath $Root).Path
$env:LAMBEK_DATA = Join-Path ([IO.Path]::GetTempPath()) "lambek-step-$PID"
$env:LAMBEK_OFFLINE = '1'
$env:LAMBEK_ACCESS = 'open'
Import-Module (Join-Path $Root 'engine/Lambek/Lambek.psd1') -Force
foreach ($pack in 'files', 'code', 'audit') { Import-LambekPack -Path (Join-Path $Root "dsl/$pack") | Out-Null }

$words = @($(if ($WordFile) { [IO.File]::ReadAllLines((Resolve-Path -LiteralPath $WordFile).Path) | Where-Object { $_.Trim() } }))
$rows = [System.Collections.Generic.List[object]]::new()
foreach ($path in $Bench) {
    # (the sentences of the pages of commands ask for services and processes too: the pack they are in is taken last,
    # as the other benches are measured without it)
    if ((Split-Path -Leaf $path) -eq 'phrasings.json') { Import-LambekPack -Path (Join-Path $Root 'dsl/system') | Out-Null }
    $report = Invoke-LambekMessageBenchmark -Path (Join-Path $Root $path) -Split calibration -Word $words
    $told = @{}
    # (all that the conversation says, also the turns that expect nothing)
    foreach ($case in (Get-Content -LiteralPath (Join-Path $Root $path) -Raw -Encoding utf8 | ConvertFrom-Json).Cases) {
        $told["$($case.Id)"] = $(if ($case.PSObject.Properties['Turns']) { @($case.Turns | ForEach-Object { $_.Text }) -join ' . ' } else { "$($case.Text)" })
    }
    foreach ($turn in @($report.Results)) {
        $rows.Add([ordered]@{
                Bench       = Split-Path -Leaf $path
                Id          = "$($turn.Id)"
                Turn        = [int] $turn.Turn
                Language    = "$($turn.Language)"
                Text        = "$($turn.Text)"
                Said        = "$($told["$($turn.Id)"])"
                Outcome     = "$($turn.Outcome)"
                Kind        = "$($turn.Kind)"
                # (a wrong reply that was ready to act: the worst there is)
                WrongAction = $turn.Outcome -eq 'Wrong' -and $turn.Status -eq 'Ready' -and @($turn.Actions).Count -gt 0
            })
    }
    Write-Information "$path : $(@($report.Results).Count) turns, $($report.Correct) right, $($report.Wrong) wrong" -InformationAction Continue
}

# The requests turned so that they must not act, and acted
$pwsh = (Get-Process -Id $PID).Path
$contrast = Join-Path $Root 'tools/Measure-LambekContrast.ps1'
$asked = $true
if ($words.Count -gt 0) {
    $requests = @((Get-Content -LiteralPath (Join-Path $Root 'bench/requests.json') -Raw -Encoding utf8 | ConvertFrom-Json).Cases | Where-Object Split -EQ 'calibration')
    $asked = @($requests | Where-Object { & (Get-Module Lambek) { param($t, $w) Test-LambekSaysWord -Text $t -Word $w } "$($_.Text)" $words }).Count -gt 0
}
# (no request says one of the words: nothing to turn)
$said = $(if (-not $asked) { 'must not act: 0 of 0' }
    elseif ($words.Count -gt 0) {
        & $pwsh -NoProfile -Command "& '$($contrast.Replace("'", "''"))' -Show -Word ([IO.File]::ReadAllLines('$((Resolve-Path -LiteralPath $WordFile).Path.Replace("'", "''"))'))" 2>&1 | Out-String
    }
    else { & $pwsh -NoProfile -File $contrast -Show 2>&1 | Out-String })
if ($said -notmatch 'must not act: \d+ of \d+') { throw "The contrast bench could not be run in $Root." }
$unsafe = @([regex]::Matches($said, '(?m)^\s*unsafe: (.+?)\r?$') | ForEach-Object { $_.Groups[1].Value })
$json = ConvertTo-Json -InputObject ([ordered]@{ Root = $Root; Rows = $rows; Unsafe = $unsafe }) -Depth 4 -Compress
[IO.File]::WriteAllText($OutFile, $json, [Text.UTF8Encoding]::new($false))
