#Requires -Version 7.6
<#
.SYNOPSIS
    Lambek learns the ending that makes a word of manner from a word that describes in a language ("rapide",
    "rapidement"; "quick", "quickly") from its treebanks, never from a list written by hand:
    engine/Lambek/Data/Forms/<language>.manner.
.DESCRIPTION
    Every word the treebanks read as an adverb (ADV) is cut after its third letter or later, two to six letters from its
    end; when what is before the cut is a word they read as an adjective (ADJ), the ending counts once. The ending
    counted most is the one of the language when it makes at least a tenth of its adverbs: French "ment", English "ly",
    Spanish, Italian and Portuguese "mente". German and Dutch adverbs are mostly their adjectives, so they learn none.
    Counts only, in integers.
.EXAMPLE
    ./tools/Learn-LambekMannerSuffix.ps1 -Language fr -Treebank ./ud/fr_gsd-ud-train.conllu
#>
param(
    [Parameter(Mandatory)]
    [string] $Language,

    # Treebanks of the language (CoNLL-U)
    [Parameter(Mandatory)]
    [string[]] $Treebank,

    [string] $OutFile = (Join-Path $PSScriptRoot "../engine/Lambek/Data/Forms/$Language.manner")
)

$ErrorActionPreference = 'Stop'
$adverbs = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$adjectives = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$treebanks = @($Treebank | ForEach-Object { (Resolve-Path -LiteralPath $_).Path })
foreach ($path in $treebanks) {
    foreach ($line in [IO.File]::ReadLines($path)) {
        if ($line.Length -eq 0 -or $line[0] -eq '#') { continue }
        $fields = $line.Split([char] 9)
        if ($fields.Count -lt 4 -or $fields[0] -notmatch '^\d+$') { continue }
        if ($fields[3] -eq 'ADV') { [void] $adverbs.Add($fields[1].ToLowerInvariant()) }
        elseif ($fields[3] -eq 'ADJ') { [void] $adjectives.Add($fields[1].ToLowerInvariant()) }
    }
}

$counted = @{}
foreach ($adverb in $adverbs) {
    foreach ($length in 2..6) {
        if ($adverb.Length - $length -lt 3) { break }
        if ($adjectives.Contains($adverb.Substring(0, $adverb.Length - $length))) {
            $ending = $adverb.Substring($adverb.Length - $length)
            $counted[$ending] = 1 + [int] $counted[$ending]
        }
    }
}
$best = @($counted.GetEnumerator() | Sort-Object @{ Expression = { $_.Value }; Descending = $true }, @{ Expression = { $_.Key } }) | Select-Object -First 1
$kept = $best -and 10 * $best.Value -ge $adverbs.Count

$out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutFile)
$writer = [IO.StreamWriter]::new($out, $false, [Text.UTF8Encoding]::new($false))
$writer.NewLine = "`n"
try {
    $writer.WriteLine("# lambek-manner 1`t$($adverbs.Count) adverbs of $(@($treebanks | ForEach-Object { "$(Split-Path $_ -Leaf) $((Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash.ToLowerInvariant())" }) -join ', ')")
    if ($kept) { $writer.WriteLine("$($best.Key)`t$($best.Value)") }
}
finally { $writer.Dispose() }
Write-Host ("  {0}: {1}" -f $Language, $(if ($kept) { "$($best.Key) ($($best.Value) of $($adverbs.Count) adverbs)" } elseif ($best) { "none ($($best.Key): $($best.Value) of $($adverbs.Count))" } else { 'none' }))
