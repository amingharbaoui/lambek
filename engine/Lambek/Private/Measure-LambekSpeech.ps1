function Measure-LambekSpeech {
    param([object[]] $Candidates, [string] $Language)

    $model = Get-LambekFluency -Language $Language
    $dictionary = Get-LambekDictionary -Language $Language
    foreach ($candidate in $Candidates) {
        $words = @($candidate.Text -split '\s+' | Where-Object { $_ }).Count
        $score = @(0.0, 1.0)
        if ($model) { $score = $model.Score($candidate.Text, $dictionary) }
        $candidate | Add-Member -NotePropertyName Words -NotePropertyValue $words -Force
        $candidate | Add-Member -NotePropertyName LogProbability -NotePropertyValue $score[0] -Force
        $candidate | Add-Member -NotePropertyName PerWord -NotePropertyValue ($score[0] / $score[1]) -Force
    }
    # (each measure from 0, the worst of the ways, to 1, the best)
    $range = {
        param([double[]] $values)
        $low = [System.Linq.Enumerable]::Min($values)
        [pscustomobject]@{ Low = $low; Width = [System.Linq.Enumerable]::Max($values) - $low }
    }
    $spread = { param($range, [double] $value) if ($range.Width -lt 1e-9) { 1.0 } else { ($value - $range.Low) / $range.Width } }
    $perWord = & $range ([double[]] @($Candidates | ForEach-Object { $_.PerWord }))
    $whole = & $range ([double[]] @($Candidates | ForEach-Object { $_.LogProbability }))
    $fewest = [System.Linq.Enumerable]::Min([int[]] @($Candidates | ForEach-Object { $_.Words }))
    foreach ($candidate in $Candidates) {
        $again = $(if ($candidate.Mentions -le 1) { 1.0 } else { 1.0 - $candidate.Repeats / ($candidate.Mentions - 1) })
        $values = [double[]] @(
            (& $spread $perWord $candidate.PerWord),
            (& $spread $whole $candidate.LogProbability),
            ($fewest / [double] $candidate.Words),
            $(if ($candidate.First) { 1.0 } else { 0.0 }),
            $again
        )
        $candidate | Add-Member -NotePropertyName Satellites -NotePropertyValue $values -Force
    }
}
