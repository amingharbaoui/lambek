function Measure-LambekQuestionGain {
    param([System.Collections.IDictionary] $Probability, [string[]] $Offered)

    # H(q) minus what is left when the answer is "something else": r H(rest / r)
    $entropy = 0.0
    foreach ($p in $Probability.Values) { if ($p -gt 0) { $entropy -= $p * [math]::Log($p, 2) } }
    $rest = @($Probability.Keys | Where-Object { $_ -notin $Offered } | ForEach-Object { $Probability[$_] })
    $r = 0.0
    foreach ($p in $rest) { $r += $p }
    $left = 0.0
    if ($r -gt 0) { foreach ($p in $rest) { if ($p -gt 0) { $left -= ($p / $r) * [math]::Log($p / $r, 2) } } }
    return $entropy - $r * $left
}
