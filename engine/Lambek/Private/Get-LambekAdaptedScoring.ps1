function Get-LambekAdaptedScoring {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Scoring,

        [datetime] $Now = [datetime]::UtcNow
    )

    # Each scorer earns trust when its vote agreed with a plan the user ran (Laplace: (agree + 1) / (all + 2)).
    # The new weights move from the default ones as evidence builds up: lambda = n / (n + 20)
    $agree = @{}
    $all = @{}
    $count = 0.0
    $entries = Get-LambekHistory
    foreach ($entry in $entries) {
        if ($entry.Outcome -ne 'done' -or -not $entry.Votes) { continue }
        $weight = Get-LambekMemoryWeight -Time $entry.Time -Now $Now
        $count += $weight
        foreach ($name in $entry.Votes.Keys) {
            $vote = [double] $entry.Votes[$name]
            if ($vote -eq 0) { continue }
            $all[$name] = $all[$name] + $weight
            if ($vote -gt 0) { $agree[$name] = $agree[$name] + $weight }
        }
    }
    if ($count -lt 1) { return $null }

    $trusted = [ordered]@{}
    $total = 0.0
    foreach ($name in $Scoring.Weights.Keys) {
        $trust = ($agree[$name] + 1) / ($all[$name] + 2)
        $trusted[$name] = $Scoring.Weights[$name] * $trust
        $total += $trusted[$name]
    }
    $lambda = $count / ($count + 20)
    $weights = [ordered]@{}
    foreach ($name in $Scoring.Weights.Keys) {
        $weights[$name] = [math]::Round((1 - $lambda) * $Scoring.Weights[$name] + $lambda * $trusted[$name] / $total, 4)
    }

    [pscustomobject]@{
        Weights     = $weights
        Threshold   = $Scoring.Threshold
        Margin      = $Scoring.Margin
        Margins     = $Scoring.Margins
        Correlation = $Scoring.Correlation
        Evidence    = [math]::Round($count, 2)
    }
}
