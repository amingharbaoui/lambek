function Get-LambekDeduced {
    [CmdletBinding()]
    param(
        # Everything held: things told, and rules told ("s'il pleut, je prends le bus")
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $Facts
    )

    # What follows from what was told, by the rules told: a rule whose condition is held gives what it says, deduced,
    # resting on the rule and on the thing that made it hold (modus ponens, again and again until nothing new comes).
    # Everything deduced goes on the blackboard as deduced, with what it rests on; nothing deduced is ever told
    $rules = @($Facts | Where-Object { $_.PSObject.Properties['Condition'] -and $_.Condition })
    if ($rules.Count -eq 0) { return @($Facts) }
    $board = Get-LambekBoard
    $board.Drop('logic')
    $known = [System.Collections.Generic.List[object]]::new()
    foreach ($fact in $Facts) { if (-not ($fact.PSObject.Properties['Condition'] -and $fact.Condition)) { $known.Add($fact) } }
    $made = [System.Collections.Generic.HashSet[string]]::new()
    $hash = { param($item) [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($item) }
    for ($round = 0; $round -lt 8; $round++) {
        $more = $false
        foreach ($rule in $rules) {
            foreach ($fact in @($known.ToArray())) {
                $entry = $board.Entry($fact)
                if ($entry -and $entry.Status -eq 'imagined') { continue }
                if (-not (Test-LambekHold -Fact $fact -Condition $rule.Condition)) { continue }
                if (-not $made.Add("$(& $hash $rule)|$(& $hash $fact)")) { continue }
                # The same thing deduced in another way is kept once
                if (@($known | Where-Object { $_.PSObject.Properties['Core'] -and "$($_.Core)" -ceq "$($rule.Then)" -and [bool] ($_.PSObject.Properties['Negated'] -and $_.Negated) -eq [bool] ($rule.PSObject.Properties['Negated'] -and $rule.Negated) }).Count -gt 0) { continue }
                $deduced = $rule.PSObject.Copy()
                foreach ($name in 'Condition', 'Then', 'ThenForm', 'Hash', 'PreviousHash', 'ReasonFor') { $deduced.PSObject.Properties.Remove($name) }
                $deduced | Add-Member -NotePropertyName Core -NotePropertyValue "$($rule.Then)" -Force
                $deduced | Add-Member -NotePropertyName Form -NotePropertyValue "$($rule.ThenForm)" -Force
                $deduced | Add-Member -NotePropertyName Deduced -NotePropertyValue $true -Force
                $deduced | Add-Member -NotePropertyName Basis -NotePropertyValue @($rule, $fact) -Force
                $ids = [int[]] @(@($rule, $fact) | ForEach-Object { $board.Entry($_) } | Where-Object { $_ } | ForEach-Object { $_.Id })
                $day = $null
                if ($deduced.PSObject.Properties['Told'] -and $deduced.Told) { $day = "$($deduced.Told)" }
                [void] $board.Put($deduced, 'deduced', 'logic', $day, "$($deduced.Core)", [bool] ($deduced.PSObject.Properties['Negated'] -and $deduced.Negated), $null, "$($deduced.Form)", $ids)
                $known.Add($deduced)
                $more = $true
            }
        }
        if (-not $more) { break }
    }
    return @(@($rules) + @($known))
}
