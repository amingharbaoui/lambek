#Requires -Version 7.6
<#
.SYNOPSIS
    What the judges of a step see: every turn of the calibration splits of the benches of messages, with its outcome,
    for Lambek as it is in a folder (the repository, or the copy where a step was tried).
.DESCRIPTION
    Run by tools/Test-LambekStep.ps1, once before a step and once after it, each in a process of its own. Only the
    calibration splits are run: the test splits stay frozen. Nothing learned on this machine is used (a data folder
    of its own), Wikidata is never asked, and every folder is open, as for ./build.ps1 -Task Benchmark.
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
    [string[]] $Bench = @('bench/messages.json', 'bench/real.json', 'bench/reasoning.json', 'bench/mintaka.json', 'bench/hunt.json')
)

$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path -LiteralPath $Root).Path
$env:LAMBEK_DATA = Join-Path ([IO.Path]::GetTempPath()) "lambek-step-$PID"
$env:LAMBEK_OFFLINE = '1'
$env:LAMBEK_ACCESS = 'open'
Import-Module (Join-Path $Root 'engine/Lambek/Lambek.psd1') -Force
foreach ($pack in 'files', 'code', 'audit') { Import-LambekPack -Path (Join-Path $Root "dsl/$pack") | Out-Null }

$rows = [System.Collections.Generic.List[object]]::new()
foreach ($path in $Bench) {
    $report = Invoke-LambekMessageBenchmark -Path (Join-Path $Root $path) -Split calibration
    foreach ($turn in @($report.Results)) {
        $rows.Add([ordered]@{
                Bench       = Split-Path -Leaf $path
                Id          = "$($turn.Id)"
                Turn        = [int] $turn.Turn
                Language    = "$($turn.Language)"
                Text        = "$($turn.Text)"
                Outcome     = "$($turn.Outcome)"
                Kind        = "$($turn.Kind)"
                # (a wrong reply that was ready to act: the worst there is)
                WrongAction = $turn.Outcome -eq 'Wrong' -and $turn.Status -eq 'Ready' -and @($turn.Actions).Count -gt 0
            })
    }
    Write-Information "$path : $(@($report.Results).Count) turns, $($report.Correct) right, $($report.Wrong) wrong" -InformationAction Continue
}
$json = ConvertTo-Json -InputObject ([ordered]@{ Root = $Root; Rows = $rows }) -Depth 4 -Compress
[IO.File]::WriteAllText($OutFile, $json, [Text.UTF8Encoding]::new($false))
