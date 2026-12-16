function Measure-LambekProposer {
    param([LambekTransformer] $Model, [object[]] $Checks)

    # For each request: the best class and its probability; a proposal is a best class that is an action,
    # at or over the threshold. It is right when it is the action the request means
    $confidence = [System.Collections.Generic.List[double]]::new()
    $right = [System.Collections.Generic.List[bool]]::new()
    $top1 = 0
    $top3 = 0
    $proposed = 0
    $proposedRight = 0
    $none = $Model.ClassIndex('none')
    foreach ($check in $Checks) {
        $probabilities = $Model.Forward($Model.EncodeWords([string[]] $check.Words), $null)
        $order = [LambekTransformer]::Rank($probabilities)
        $label = $Model.ClassIndex($check.Label)
        if ($order[0] -eq $label) { $top1++ }
        if ($label -in @($order[0..2])) { $top3++ }
        if ($order[0] -eq $none) { continue }
        $confidence.Add($probabilities[$order[0]])
        $right.Add($order[0] -eq $label)
        if ($probabilities[$order[0]] -ge $Model.Threshold) {
            $proposed++
            if ($order[0] -eq $label) { $proposedRight++ }
        }
    }
    $precision = 0.0
    if ($proposed -gt 0) { $precision = [math]::Round($proposedRight / $proposed, 4) }
    [pscustomobject]@{
        Total      = $Checks.Count
        Top1       = [math]::Round($top1 / [math]::Max(1, $Checks.Count), 4)
        Top3       = [math]::Round($top3 / [math]::Max(1, $Checks.Count), 4)
        Proposed   = $proposed
        Precision  = $precision
        Confidence = [double[]] $confidence.ToArray()
        Right      = [bool[]] $right.ToArray()
    }
}
