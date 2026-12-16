function Get-LambekQuestionOption {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Evidence,

        [Parameter(Mandatory)]
        [object[]] $Ranked
    )

    # The actions to offer when Lambek asks: the two it hesitates between, and a third one only when it is worth
    # reading. Each action gets its calibrated probability, normalized over the candidates (q). Asking "A, B, or
    # something else?" gains IG = H(q) - r H(q | other), r the mass of the rest; a third option is added when it gains
    # at least 0.1 bit more. Shannon entropy in bits
    $ids = @($Ranked | ForEach-Object { $_.Action.Id } | Select-Object -Unique)
    $chosen = @($ids | Select-Object -First 2)
    $fusion = Get-LambekFusion
    if (-not $fusion -or $ids.Count -lt 3) { return [pscustomobject]@{ Actions = $chosen; Gain = $null } }
    $rows = @(Get-LambekSignalRow -Evidence $Evidence)
    $mass = [ordered]@{}
    foreach ($id in $ids) {
        $row = @($rows | Where-Object Action -EQ $id)[0]
        if (-not $row) { continue }
        $mass[$id] = [math]::Max(1e-6, $fusion.Probability($fusion.Fuse($row.Values, $fusion.Weights)))
    }
    $total = 0.0
    foreach ($value in $mass.Values) { $total += $value }
    if ($total -le 0 -or @($chosen | Where-Object { -not $mass.Contains($_) }).Count -gt 0) { return [pscustomobject]@{ Actions = $chosen; Gain = $null } }
    $q = [ordered]@{}
    foreach ($id in $mass.Keys) { $q[$id] = $mass[$id] / $total }

    $gain = Measure-LambekQuestionGain -Probability $q -Offered $chosen
    $third = @($q.Keys | Where-Object { $_ -notin $chosen } | Sort-Object { - $q[$_] }, { $_ } | Select-Object -First 1)
    if ($third.Count -gt 0) {
        $more = Measure-LambekQuestionGain -Probability $q -Offered (@($chosen) + $third)
        if ($more - $gain -ge 0.1) { $chosen = @($chosen) + $third; $gain = $more }
    }
    return [pscustomobject]@{ Actions = $chosen; Gain = [math]::Round($gain, 3) }
}
