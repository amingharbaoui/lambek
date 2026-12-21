#Requires -Version 7.6
<#
.SYNOPSIS
    The verified step (4.9a): one door for every change learned. The change is tried in a copy of Lambek, the judges
    measure it before and after, and it is kept only if none of them refuses it.
.DESCRIPTION
    A step is a script that changes files in a folder (a learner run again on a larger corpus, a list learned, a weight
    moved). Test-LambekStep copies engine, dsl, bench and tools into a folder of its own, runs the step there, and has
    the judges compare Lambek before and after on the calibration splits of the benches (Compare-LambekStep says which
    judges and in what order). Each measure runs in a process of its own, one after the other. What was measured before
    a step is kept for the next step tried on the same Lambek (by the hash of its files).

    The one who proposes the step says first what it expects (-Predict: turns gained, lost, wrong). Its hash is written
    to journal/steps.jsonl before anything is measured, then what was observed: the journal shows how well proposals
    know what they do.

    A refused step goes to the sealed box, journal/refused.jsonl: the step, the judge that refused it, why, and the
    turns it broke. Nothing there is ever read by Lambek to answer or to learn (a test checks it): it shows where
    Lambek is weak, and the turns it broke are counter-examples for the steps to come.

    With -Keep, a step accepted is copied into the repository (never committed). Without it, it is only judged.
.EXAMPLE
    ./tools/Test-LambekStep.ps1 -Name 'logic words from more pairs' -Predict @{ Gained = 2; Lost = 0 } -Apply {
        param($Root)
        & "$Root/tools/Learn-LambekLogicWords.ps1" -Language fr -Pairs 200000
    }
#>
param(
    # What the step is, in a few words
    [Parameter(Mandatory)]
    [string] $Name,

    # The step: a script that changes files in the folder it is given
    [Parameter(Mandatory)]
    [scriptblock] $Apply,

    # What the step is expected to do, said before it is measured: Gained, Lost, Wrong (turns)
    [hashtable] $Predict = @{},

    # The step only says the same thing shorter: it may enter without gaining a turn if its files are said shorter
    [switch] $Simplify,

    # Copy a step accepted into the repository
    [switch] $Keep,

    # Where the journal and the sealed box are written
    [string] $Journal = (Join-Path $PSScriptRoot '../journal')
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$pwsh = (Get-Process -Id $PID).Path
$env:LAMBEK_OFFLINE = '1'
$env:LAMBEK_ACCESS = 'open'
New-Item -ItemType Directory -Path $Journal -Force | Out-Null
$steps = Join-Path $Journal 'steps.jsonl'
$box = Join-Path $Journal 'refused.jsonl'
$parts = 'engine', 'dsl', 'bench', 'tools'

$write = {
    param([string] $Path, [object] $Data)
    [IO.File]::AppendAllText($Path, (ConvertTo-Json -InputObject $Data -Depth 8 -Compress) + "`n", [Text.UTF8Encoding]::new($false))
}

# The files of a folder and their hashes (paths with / on every system)
$hashes = {
    param([string] $Folder)
    $found = [ordered]@{}
    foreach ($part in $parts) {
        $path = Join-Path $Folder $part
        if (-not (Test-Path -LiteralPath $path)) { continue }
        foreach ($file in @(Get-ChildItem -LiteralPath $path -Recurse -File | Sort-Object FullName)) {
            $relative = [IO.Path]::GetRelativePath($Folder, $file.FullName).Replace('\', '/')
            if ($relative -match '/(bin|obj|node_modules)/') { continue }
            $found[$relative] = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
        }
    }
    return $found
}

# How long a file is said, compressed (0 when there is none): the description a step makes longer or shorter
$length = {
    param([string] $Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return 0L }
    $bytes = [IO.File]::ReadAllBytes($Path)
    $memory = [IO.MemoryStream]::new()
    $zip = [IO.Compression.GZipStream]::new($memory, [IO.Compression.CompressionLevel]::SmallestSize, $true)
    $zip.Write($bytes, 0, $bytes.Length)
    $zip.Dispose()
    return [long] $memory.Length
}

# What the judges see of Lambek in a folder: the turns of the benches, and the sentences that must not act and acted
$measure = {
    param([string] $Folder)
    $out = Join-Path ([IO.Path]::GetTempPath()) "lambek-step-rows-$PID.json"
    & $pwsh -NoProfile -File (Join-Path $root 'tools/Measure-LambekStep.ps1') -Root $Folder -OutFile $out | Out-Host
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $out)) { throw "The benches could not be run in $Folder." }
    $rows = @((Get-Content -LiteralPath $out -Raw -Encoding utf8 | ConvertFrom-Json).Rows)
    Remove-Item -LiteralPath $out -Force
    $said = & $pwsh -NoProfile -File (Join-Path $Folder 'tools/Measure-LambekContrast.ps1') 2>&1 | Out-String
    $match = [regex]::Match($said, 'must not act: (\d+) of (\d+)')
    if (-not $match.Success) { throw "The contrast bench could not be run in $Folder." }
    return [pscustomobject]@{ Rows = $rows; Unsafe = [int] $match.Groups[1].Value }
}

# 1. What is expected, written before anything is measured
$prediction = ConvertTo-Json -InputObject ([ordered]@{ Name = $Name; Predict = $Predict }) -Depth 4 -Compress
$predicted = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($prediction)))
& $write $steps ([ordered]@{ Day = (Get-Date).ToUniversalTime().ToString('o'); Name = $Name; State = 'predicted'; Predict = $Predict; Hash = $predicted })

# 2. The step, in a copy
$copy = Join-Path ([IO.Path]::GetTempPath()) "lambek-step-copy-$PID"
if (Test-Path -LiteralPath $copy) { Remove-Item -LiteralPath $copy -Recurse -Force }
New-Item -ItemType Directory -Path $copy -Force | Out-Null
foreach ($part in $parts) { Copy-Item -LiteralPath (Join-Path $root $part) -Destination $copy -Recurse }
$was = & $hashes $copy
& $Apply $copy
$now = & $hashes $copy
$changed = @(@($was.Keys) + @($now.Keys) | Select-Object -Unique | Where-Object { $was[$_] -ne $now[$_] } | Sort-Object)

$lengthBefore = 0L
$lengthAfter = 0L
foreach ($file in $changed) {
    $lengthBefore += & $length (Join-Path $root $file)
    $lengthAfter += & $length (Join-Path $copy $file)
}
$benchChanged = @($changed | Where-Object { $_ -like 'bench/*' }).Count -gt 0

# 3. The judges. Lambek before the step is measured once for the same files
$before = [pscustomobject]@{ Rows = @(); Unsafe = 0 }
$after = [pscustomobject]@{ Rows = @(); Unsafe = 0 }
if (-not $benchChanged -and $changed.Count -gt 0) {
    $signature = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes((@($was.Keys | ForEach-Object { "$_=$($was[$_])" }) -join "`n"))))
    $cache = Join-Path ([IO.Path]::GetTempPath()) "lambek-step-before-$signature.json"
    if (Test-Path -LiteralPath $cache) { $before = Get-Content -LiteralPath $cache -Raw -Encoding utf8 | ConvertFrom-Json }
    else {
        $before = & $measure $root
        [IO.File]::WriteAllText($cache, (ConvertTo-Json -InputObject $before -Depth 4 -Compress), [Text.UTF8Encoding]::new($false))
    }
    $after = & $measure $copy
}
Import-Module (Join-Path $root 'engine/Lambek/Lambek.psd1') -Force
$verdict = & (Get-Module Lambek) {
    param($Before, $After, $Bench, $None, $Shorter)
    Compare-LambekStep -Before $Before -After $After -BenchChanged:$Bench -Unchanged:$None -Simplify:$Shorter
} ([pscustomobject]@{ Rows = $before.Rows; Unsafe = $before.Unsafe; Length = $lengthBefore }) ([pscustomobject]@{ Rows = $after.Rows; Unsafe = $after.Unsafe; Length = $lengthAfter }) $benchChanged ($changed.Count -eq 0) ([bool] $Simplify)

# 4. What was observed, next to what was expected
$observed = [ordered]@{ Gained = $verdict.Gained.Count; Lost = $verdict.Lost.Count; Wrong = $verdict.Wrong.Count; WrongActions = $verdict.WrongActions.Count; Unsafe = $verdict.Unsafe; Length = $verdict.Length }
# (not said when the step was refused before it was measured)
$measured = -not $benchChanged -and $changed.Count -gt 0
$held = $(if ($measured -and $Predict.Count) { $true } else { $null })
foreach ($key in @($Predict.Keys)) {
    if ($measured -and $observed.Contains($key) -and [int] $Predict[$key] -ne [int] $observed[$key]) { $held = $false }
}
$entry = [ordered]@{
    Day       = (Get-Date).ToUniversalTime().ToString('o')
    Name      = $Name
    State     = $(if ($verdict.Accepted) { 'accepted' } else { 'refused' })
    Hash      = $predicted
    Changed   = $changed
    Simplify  = [bool] $Simplify
    Predict   = $Predict
    Observed  = $observed
    Held      = $held
    Judge     = $verdict.Judge
    Reason    = $verdict.Reason
    Languages = $verdict.Languages
}
& $write $steps $entry

# 5. A step refused goes to the sealed box, with the turns it broke; a step accepted is kept if asked
if (-not $verdict.Accepted) {
    $broke = [ordered]@{}
    foreach ($turn in @(@($verdict.WrongActions) + @($verdict.Wrong) + @($verdict.Lost))) {
        $broke["$($turn.Bench)|$($turn.Id)|$($turn.Turn)"] = $turn
    }
    $entry['Broke'] = @($broke.Values)
    $entry['Files'] = [ordered]@{}
    foreach ($file in $changed) { $entry['Files'][$file] = $now[$file] }
    & $write $box $entry
}
elseif ($Keep) {
    foreach ($file in $changed) {
        $target = Join-Path $root $file
        if ($now.Contains($file)) {
            New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
            Copy-Item -LiteralPath (Join-Path $copy $file) -Destination $target -Force
        }
        elseif (Test-Path -LiteralPath $target) { Remove-Item -LiteralPath $target -Force }
    }
}
Remove-Item -LiteralPath $copy -Recurse -Force

Write-Host ''
Write-Host "Step: $Name"
Write-Host "  changed   $($changed.Count) files"
Write-Host "  gained    $($observed.Gained)   lost $($observed.Lost)   wrong $($observed.Wrong)   wrong actions $($observed.WrongActions)"
Write-Host "  contrast  $($verdict.Unsafe.Before) -> $($verdict.Unsafe.After)   length $lengthBefore -> $lengthAfter"
Write-Host "  predicted $(if (-not $Predict.Count) { 'nothing said' } elseif ($null -eq $held) { 'not measured' } elseif ($held) { 'held' } else { 'did not hold' })"
if ($verdict.Accepted) { Write-Host "  accepted$(if ($Keep) { ' and kept' } else { ' (not kept: -Keep to keep it)' })" }
else { Write-Host "  refused by '$($verdict.Judge)': $($verdict.Reason)" }
$verdict
if (-not $verdict.Accepted) { exit 1 }
