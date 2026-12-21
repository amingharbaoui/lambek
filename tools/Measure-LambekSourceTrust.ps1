#Requires -Version 7.6
<#
.SYNOPSIS
    How often each source an answer can rest on was right: Wikidata, each dictionary, the words themselves. Written to
    engine/Lambek/Data/trust.json, which says how sure the weakest link of an answer is.
.DESCRIPTION
    The calibration splits of the benches of messages are run as Invoke-LambekMessageBenchmark runs them, and for each
    turn that answered with a new proof, every source it rests on counts the answer: right when the bench says the
    answer is right, wrong when it says it is wrong. A wrong answer counts against every source it rests on, since the
    bench does not say which one failed (each source is blamed, none is spared). What the user told, a calculation and
    what is only assumed are no sources here: the answer is about them (Get-LambekSourceTrust). The test splits are
    never run: they are frozen.
    The counts hold for the population of the benches: a source used on other questions may be right more or less
    often. Run again when a bench or a source changes.
.EXAMPLE
    ./tools/Measure-LambekSourceTrust.ps1
#>
param(
    # The benches whose calibration splits are run
    [string[]] $Bench = @('bench/messages.json', 'bench/reasoning.json', 'bench/mintaka.json', 'bench/real.json'),

    [string] $OutFile = (Join-Path $PSScriptRoot '../engine/Lambek/Data/trust.json')
)

$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot '..'
$env:LAMBEK_DATA = Join-Path ([IO.Path]::GetTempPath()) "lambek-trust-$PID"
$env:LAMBEK_OFFLINE = '1'
$env:LAMBEK_ACCESS = 'open'
Import-Module (Join-Path $root 'engine/Lambek/Lambek.psd1') -Force
foreach ($pack in 'files', 'code', 'audit') { Import-LambekPack -Path (Join-Path $root "dsl/$pack") | Out-Null }

$counts = [ordered]@{}
$answered = 0
foreach ($path in $Bench) {
    $results = (Invoke-LambekMessageBenchmark -Path (Join-Path $root $path) -Split calibration).Results
    foreach ($turn in @($results)) {
        if ($turn.Outcome -notin 'Correct', 'Wrong' -or $turn.Kind -in 'NotUnderstood', 'Abstained', 'Asked', 'Empty') { continue }
        $sources = @($turn.Rests | Where-Object { $_.Kind -notin 'told', 'calculation', 'assumed' } | ForEach-Object { "$($_.Kind)|$($_.Name)" } | Select-Object -Unique)
        if ($sources.Count -eq 0) { continue }
        $answered++
        foreach ($key in $sources) {
            if (-not $counts.Contains($key)) { $counts[$key] = [ordered]@{ Right = 0; Wrong = 0; Benches = [System.Collections.Generic.SortedSet[string]]::new() } }
            if ($turn.Outcome -eq 'Correct') { $counts[$key].Right++ } else { $counts[$key].Wrong++ }
            [void] $counts[$key].Benches.Add((Split-Path -Leaf $path))
        }
    }
    Write-Information "$path : $answered answers resting on a source so far" -InformationAction Continue
}

$rows = @(foreach ($key in @($counts.Keys | Sort-Object)) {
        $kind, $name = $key -split '\|', 2
        [ordered]@{ Kind = $kind; Name = $name; Right = $counts[$key].Right; Wrong = $counts[$key].Wrong; Benches = @($counts[$key].Benches) }
    })
$data = [ordered]@{
    Description = 'How often each source an answer can rest on was right, on the calibration splits of ' + ((@($Bench | ForEach-Object { Split-Path -Leaf $_ })) -join ', ') +
    ', counted by tools/Measure-LambekSourceTrust.ps1: each answer with a new proof counts for every source it rests on, right or wrong as the bench says. Lambek takes (right + 1) / (checked + 2) as how sure a source is, and the least sure source of an answer as how sure the answer is.'
    Sources     = $rows
}
$json = ConvertTo-Json -InputObject $data -Depth 5
[IO.File]::WriteAllText((Resolve-Path -LiteralPath (Split-Path -Parent $OutFile)).Path + '/' + (Split-Path -Leaf $OutFile), $json + "`n", [Text.UTF8Encoding]::new($false))
foreach ($row in $rows) { Write-Information ("{0} {1}: right {2}, wrong {3}" -f $row.Kind, $row.Name, $row.Right, $row.Wrong) -InformationAction Continue }
