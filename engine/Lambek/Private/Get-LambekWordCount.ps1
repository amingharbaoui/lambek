function Get-LambekWordCount {
    # How often each word is written in the texts Lambek read (Data/Speech/<language>.counts.gz, written by
    # tools/Build-LambekWordCounts.ps1), and how often a word the language model reads as its kind is written on
    # average; read once; nothing for a language without them
    param([string] $Language)

    if ($null -eq $script:WordCounts) { $script:WordCounts = @{} }
    if (-not $script:WordCounts.ContainsKey($Language)) {
        $found = $null
        $path = Join-Path $PSScriptRoot "../Data/Speech/$Language.counts.gz"
        $model = Get-LambekFluency -Language $Language
        if ($model -and (Test-Path -LiteralPath $path -PathType Leaf)) {
            $counts = [LambekWordCounts]::Load([IO.Path]::GetFullPath($path))
            $average = [LambekWordCounts]::RareAverage($counts, $model)
            if ($average -gt 0) { $found = [pscustomobject]@{ Counts = $counts; Average = $average } }
        }
        $script:WordCounts[$Language] = $found
    }
    return $script:WordCounts[$Language]
}
