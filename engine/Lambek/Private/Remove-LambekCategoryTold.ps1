function Remove-LambekCategoryTold {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'The user asked for it in words: "forget that Rex is a dog".')]
    param(
        # What was told and is forgotten (Find-LambekForgotten); none: said so
        [object[]] $Gone,
        # Whether something told has all the words of the sentence to forget, though it does not say it
        [switch] $Near,
        [string] $Language,
        # The sentence to forget as it was said: what is forgotten of a sentence told of several ("Rex et Max sont des
        # chiens") is said in it, as that sentence is only forgotten for one of them
        [string] $Said
    )

    # What was told that says what the sentence to forget says, the same whatever words said it, is forgotten; then what
    # was concluded from it is worked out again from what is still told, and what no longer follows is said
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $say = (Get-LambekLexicon -Language $Language).Dialogue.Say
    $gone = @($Gone | Where-Object { $_ })
    if ($gone.Count -eq 0) {
        # (a language that has learned no words for it says nothing here)
        $none = $(if ($Near) { $data['ForgotCannot'] } else { $data['ForgotNone'] })
        if (-not $none) { return $null }
        $script:ForgotNow = $true
        return [pscustomobject]@{ Language = $Language; Reply = $none; Facts = @() }
    }
    $lines = [System.Collections.Generic.List[string]]::new()
    # (a language that has learned no words for it says it understood, and names the sentences alone)
    if ($data['Forgot']) { $lines.Add($data['Forgot']) }
    elseif ($say['Noted']) { $lines.Add(($say['Noted'] -f '').Trim()) }
    $shown = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    # (a sentence told of several is one that more than one thing told was kept from)
    $everything = @(@((Get-LambekTold).ToArray()) + @((Get-LambekToldJournal).ToArray()) | Where-Object { $_ -and $_.PSObject.Properties['Joined'] -and $_.Joined })
    $several = { param($fact) @($everything | Where-Object { "$($_.Joined)" -ceq "$($fact.Joined)" -and "$($_.Told)" -eq "$($fact.Told)" -and -not [object]::ReferenceEquals($_, $fact) -and -not ($_.PSObject.Properties['Hash'] -and $fact.PSObject.Properties['Hash'] -and $_.Hash -and "$($_.Hash)" -eq "$($fact.Hash)") }).Count -gt 0 }
    foreach ($fact in $gone) {
        $line = "- $(Format-LambekFact -Fact $fact -Language $Language -Register 'vous' -Bare)"
        if ($Said -and $fact.PSObject.Properties['Joined'] -and $fact.Joined -and (& $several $fact)) {
            $alone = ConvertTo-LambekOtherSide -Text $Said.Trim() -Language $Language -Register 'vous'
            if (-not $alone) { $alone = $Said.Trim() }
            $alone = $alone.Trim().TrimEnd('.', '!', ';').Trim()
            $line = "- $($alone.Substring(0, 1).ToUpperInvariant())$($alone.Substring(1))."
        }
        if ($shown.Add($line)) { $lines.Add($line) }
    }
    Remove-LambekToldFact -Facts $gone
    # (for the request read without the words said around it: what it forgot is said, New-LambekPlan, and so is that
    # nothing was found to forget)
    $script:ForgotNow = $true
    Set-LambekLastProof
    # (what is forgotten is said whatever happens after: what fell with it is worked out next, and what cannot be is
    # not said)
    try {
        $premises = [System.Collections.Generic.List[object]]::new()
        foreach ($entry in @(Get-LambekCategoryKnown -Language $Language)) { if ($entry.Item.Kind -notin 'believe', 'notbelieve') { $premises.Add($entry) } }
        Add-LambekCategoryAssumed -Premises $premises -Items @() -Language $Language
        $set = Get-LambekCategoryStatementSet -Premises $premises
        $keys = [string[]] @($premises | ForEach-Object { Get-LambekCategorySignature -Item $_.Item })
        $fallen = @(Get-LambekDerivationFallen -Gone $gone -Statements $set.Statements -Atoms $set.Atoms -Keys $keys)
        Add-LambekFallenLine -Lines $lines -Fallen $fallen -Data $data
    }
    catch { Write-Verbose "What fell with what was forgotten could not be worked out: $($_.Exception.Message)" }
    return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = @() }
}
