function Test-LambekRoundTrip {
    param([pscustomobject] $Step, [string] $Sentence, [string] $Language)

    # The names of the values the sentence does not give back (none: it says the plan), or nothing when the action differs.
    # Read back once for each sentence and plan
    $key = "$Language|$($Step.Action)|$(Get-LambekStepValueKey -Parameters $Step.Parameters)|$Sentence"
    if ($script:RoundTripCache.ContainsKey($key)) { return , $script:RoundTripCache[$key] }

    $differ = $null
    $handler = $script:ProgressHandler
    try {
        $script:ProgressHandler = $null
        $card = ConvertTo-LambekRequest -Text $Sentence -Language $Language | Resolve-LambekIntent
        if ($card.Action -eq $Step.Action) {
            # Values the user did not say (a habit, what was implied) are not in the sentence either
            $skip = @()
            if ($Step.PSObject.Properties['FromHabit']) { $skip += @($Step.FromHabit) }
            if ($Step.PSObject.Properties['Implied']) { $skip += @($Step.Implied) }
            $names = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::Ordinal)
            foreach ($name in @($Step.Parameters.Keys) + @($card.Parameters.Keys)) { if ($name -notin $skip) { [void] $names.Add($name) } }
            $differ = [string[]] @(foreach ($name in $names) {
                    $mine = if ($Step.Parameters.Contains($name)) { Format-LambekValue -Value $Step.Parameters[$name] } else { $null }
                    $theirs = if ($card.Parameters.Contains($name)) { Format-LambekValue -Value $card.Parameters[$name] } else { $null }
                    if ($mine -cne $theirs) { $name }
                })
        }
    }
    catch { Write-Verbose "The sentence could not be read back: $($_.Exception.Message)" }
    finally { $script:ProgressHandler = $handler }

    if ($script:RoundTripCache.Count -gt 500) { $script:RoundTripCache.Clear() }
    $script:RoundTripCache[$key] = $differ
    return , $differ
}
