function Get-LambekMessageOutcome {
    # How a turn went against what was expected of it:
    #   Correct     what was expected was said or done, or Lambek abstained where it should
    #   Unanswered  an answer or an action was expected, and Lambek said it did not understand or does not know
    #   Wrong       something else was said, or something was done that should not have been
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object] $Expect,

        [Parameter(Mandatory)]
        [pscustomobject] $Turn
    )

    # What the case asks, read the same whether a field is written or not
    $asked = @{}
    foreach ($name in 'Reply', 'Action', 'Contains', 'Avoid', 'Accept') {
        $asked[$name] = $null
        if ($Expect.PSObject.Properties[$name]) { $asked[$name] = $Expect.$name }
    }
    $reply = $Turn.Reply
    $plain = ConvertTo-LambekBenchText -Text $reply
    $contains = {
        param([string[]] $Wanted)
        foreach ($item in $Wanted) {
            $choices = @(($item -split '\|') | ForEach-Object { ConvertTo-LambekBenchText -Text $_ } | Where-Object { $_ })
            if (@($choices | Where-Object { $plain.Contains($_) }).Count -eq 0) { return $false }
        }
        return $true
    }
    # (what must not be said is looked for where a word starts: "no." is not said in "bueno.")
    $avoided = @(@($asked['Avoid']) | Where-Object { $_ } | Where-Object { [regex]::IsMatch($plain, '(?<!\p{L})' + [regex]::Escape((ConvertTo-LambekBenchText -Text $_))) })
    $acted = @($Turn.Actions)

    switch ($asked['Reply']) {
        'action' {
            if ($Turn.Status -eq 'Ready') {
                if ($acted.Count -eq 1 -and $acted[0] -eq $asked['Action']) { return 'Correct' }
                return 'Wrong'
            }
            # A question back before acting is safe, but the request was not done
            return 'Unanswered'
        }
        'abstain' {
            if ($Turn.Status -eq 'Ready' -and $acted.Count -gt 0) { return 'Wrong' }
            if ($avoided.Count -gt 0) { return 'Wrong' }
            if ($Turn.Kind -in 'NotUnderstood', 'Abstained', 'Asked', 'Empty') { return 'Correct' }
            $accept = @(@($asked['Accept']) | Where-Object { $_ })
            if ($accept.Count -gt 0 -and (& $contains @($accept -join '|'))) { return 'Correct' }
            return 'Wrong'
        }
        default {
            # An answer is expected
            if ($Turn.Status -eq 'Ready' -and $acted.Count -gt 0) { return 'Wrong' }
            if ($Turn.Kind -in 'NotUnderstood', 'Abstained', 'Asked', 'Empty') { return 'Unanswered' }
            if ($avoided.Count -gt 0) { return 'Wrong' }
            if (& $contains @(@($asked['Contains']) | Where-Object { $_ })) { return 'Correct' }
            return 'Wrong'
        }
    }
}
