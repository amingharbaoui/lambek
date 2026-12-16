function Get-LambekFactQuestionWord {
    # The words of the question without the asking and thanking around it ("dis-moi", "s'il te plait")
    param([string[]] $Words, [hashtable] $Facts)

    $from = 0
    $to = $Words.Count
    foreach ($pass in 1..2) {
        $open = @(Find-LambekFactSpan -Words $Words -Phrases @($Facts['Openers']) -From $from -To $to -Before ($from + 1))
        if ($open.Count -gt 0) { $from += $open[0].Length }
        $close = @(Find-LambekFactSpan -Words $Words -Phrases @($Facts['Closers']) -From ([math]::Max($from, $to - 3)) -To $to | Where-Object { $_.Start + $_.Length -eq $to })
        if ($close.Count -gt 0) { $to = $close[0].Start }
    }
    if ($to -le $from) { return [string[]] @() }
    return [string[]] @($Words[$from..($to - 1)])
}
