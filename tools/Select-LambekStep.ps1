#Requires -Version 7.6
<#
.SYNOPSIS
    Sorts a batch of things learned (words, names, phrasings) before the door of the verified step: finds the ones that
    break something, puts them in the sealed box, and gives back the others.
.DESCRIPTION
    tools/Test-LambekStep.ps1 judges a step whole: one bad word in a hundred refuses the hundred. Here each thing
    learned says its own words, and only the sentences of the calibration splits (and the requests that must not act)
    that say one of these words are read, before and after: a word that is in no sentence cannot change its reading.

    When a batch breaks a turn (a wrong action, a wrong reply, a sentence that must not act and acts, a turn no longer
    right), the things whose words are in that sentence are tried apart from the others; when none is, the batch is
    halved. A thing alone that breaks a turn goes to the sealed box, journal/refused.jsonl, with the turns it broke.

    What is given back has broken nothing in the sentences read: it still goes through the door, once, whole.
.EXAMPLE
    $kept = ./tools/Select-LambekStep.ps1 -Name 'words of tldr' -Item $words -Apply {
        param($Root, $Items)
        Add-Content -LiteralPath "$Root/engine/Lambek/Data/..." -Value $Items.Line
    }
#>
param(
    # What the batch is, in a few words
    [Parameter(Mandatory)]
    [string] $Name,

    # The things learned: each has Word (what a sentence says when it is concerned), and what -Apply needs
    [Parameter(Mandatory)]
    [AllowEmptyCollection()]
    [object[]] $Item,

    # Writes some of them into the folder it is given
    [Parameter(Mandatory)]
    [scriptblock] $Apply,

    # The benches read
    [string[]] $Bench,

    # Where the sealed box is written
    [string] $Journal = (Join-Path $PSScriptRoot '../journal')
)

$ErrorActionPreference = 'Stop'
if ($Item.Count -eq 0) { return }
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$pwsh = (Get-Process -Id $PID).Path
New-Item -ItemType Directory -Path $Journal -Force | Out-Null
$box = Join-Path $Journal 'refused.jsonl'
Import-Module (Join-Path $root 'engine/Lambek/Lambek.psd1') -Force
$says = { param([string] $Text, [string[]] $Words) & (Get-Module Lambek) { param($t, $w) Test-LambekSaysWord -Text $t -Word $w } $Text $Words }

$copy = Join-Path ([IO.Path]::GetTempPath()) "lambek-select-$PID"
$wordFile = "$copy.words"
$out = "$copy.json"

# What the judges see in a folder, of the sentences that say one of these words
$measure = {
    param([string] $Folder, [string[]] $Words)
    [IO.File]::WriteAllLines($wordFile, [string[]] @($Words | Sort-Object -Unique))
    $more = @{}
    if ($Bench) { $more.Bench = $Bench }
    $call = "& '$((Join-Path $root 'tools/Measure-LambekStep.ps1').Replace("'", "''"))' -Root '$($Folder.Replace("'", "''"))' -OutFile '$($out.Replace("'", "''"))' -WordFile '$($wordFile.Replace("'", "''"))'"
    if ($Bench) { $call += " -Bench $(@($Bench | ForEach-Object { "'$($_.Replace("'", "''"))'" }) -join ',')" }
    & $pwsh -NoProfile -Command $call 6>&1 | ForEach-Object { Write-Verbose "$_" }
    if (-not (Test-Path -LiteralPath $out)) { throw "The benches could not be run in $Folder." }
    $seen = Get-Content -LiteralPath $out -Raw -Encoding utf8 | ConvertFrom-Json
    Remove-Item -LiteralPath $out -Force
    return $seen
}

# Lambek as it is, of every word of the batch, measured once
$every = @($Item | ForEach-Object { $_.Word } | Where-Object { $_ } | Sort-Object -Unique)
$before = & $measure $root $every
$was = @{}
foreach ($row in @($before.Rows)) { $was["$($row.Bench)|$($row.Id)|$($row.Turn)"] = $row }
Write-Host "$Name`: $($Item.Count) things, $($was.Count) turns that say one of their words"

# The turns a batch breaks (kept: what was already accepted, written with it)
$tries = 0
$broken = {
    param([object[]] $Kept, [object[]] $Items)
    if (Test-Path -LiteralPath $copy) { Remove-Item -LiteralPath $copy -Recurse -Force }
    New-Item -ItemType Directory -Path $copy -Force | Out-Null
    foreach ($part in 'engine', 'dsl', 'bench', 'tools') { Copy-Item -LiteralPath (Join-Path $root $part) -Destination $copy -Recurse }
    & $Apply $copy @(@($Kept) + @($Items) | Where-Object { $_ }) | Out-Null
    $words = @($Items | ForEach-Object { $_.Word } | Where-Object { $_ } | Sort-Object -Unique)
    $after = & $measure $copy $words
    foreach ($row in @($after.Rows)) {
        $old = $was["$($row.Bench)|$($row.Id)|$($row.Turn)"]
        if (-not $old) { continue }
        if (($row.Outcome -eq 'Wrong' -and $old.Outcome -ne 'Wrong') -or ($row.WrongAction -and -not $old.WrongAction) -or ($old.Outcome -eq 'Correct' -and $row.Outcome -ne 'Correct')) {
            [pscustomobject]@{ Bench = $row.Bench; Id = $row.Id; Turn = $row.Turn; Language = $row.Language; Text = $row.Text; Said = $row.Said; Before = $old.Outcome; After = $row.Outcome }
        }
    }
    foreach ($line in @($after.Unsafe | Where-Object { $_ -and $_ -notin @($before.Unsafe) })) {
        [pscustomobject]@{ Bench = 'contrast'; Id = ''; Turn = 0; Language = ''; Text = $line; Said = $line; Before = 'Held'; After = 'Unsafe' }
    }
}

$refused = [System.Collections.Generic.List[object]]::new()
$sift = {
    param([object[]] $Kept, [object[]] $Items)
    if ($Items.Count -eq 0) { return }
    $script:tries++
    $turns = @(& $broken $Kept $Items)
    if ($turns.Count -eq 0) { return $Items }
    if ($Items.Count -eq 1) {
        $refused.Add([pscustomobject]@{ Item = $Items[0]; Broke = $turns })
        $entry = [ordered]@{ Day = (Get-Date).ToUniversalTime().ToString('o'); Name = $Name; State = 'refused'; Judge = 'sorted'; Word = @($Items[0].Word); Reason = "$($turns.Count) turns broken by it alone"; Broke = $turns }
        [IO.File]::AppendAllText($box, (ConvertTo-Json -InputObject $entry -Depth 8 -Compress) + "`n", [Text.UTF8Encoding]::new($false))
        return
    }
    # The things the broken sentences say, apart from the others
    $suspects = @($Items | Where-Object { $words = @($_.Word); @($turns | Where-Object { & $says $_.Said $words }).Count -gt 0 })
    if ($suspects.Count -gt 0 -and $suspects.Count -lt $Items.Count) { $first = @($Items | Where-Object { $_ -notin $suspects }); $rest = $suspects }
    else { $half = [int] [math]::Ceiling($Items.Count / 2); $first = @($Items[0..($half - 1)]); $rest = @($Items[$half..($Items.Count - 1)]) }
    $good = @(& $sift $Kept $first)
    $good
    & $sift @(@($Kept) + $good | Where-Object { $_ }) $rest
}

try { $kept = @(& $sift @() $Item) }
finally {
    if (Test-Path -LiteralPath $copy) { Remove-Item -LiteralPath $copy -Recurse -Force }
    foreach ($file in $wordFile, $out) { if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force } }
}
foreach ($one in $refused) { Write-Host "  refused $(@($one.Item.Word) -join ', '): $($one.Broke[0].Before) -> $($one.Broke[0].After) for ""$($one.Broke[0].Text)""" }
Write-Host "  kept $($kept.Count), refused $($refused.Count), in $tries tries"
$kept
