function Resolve-LambekPronounNoun {
    # "Verwijder ze" after "toon de .log bestanden in C:\Temp": the message read with the noun of the plan in the place
    # of the pronoun ("verwijder bestanden"), which says which action its verb is, then given the values of the plan.
    # Nothing when it is still not one action alone
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan,

        [Parameter(Mandatory)]
        [string] $Text,

        [Parameter(Mandatory)]
        [string] $Language,

        # The values of the things the pronoun stands for
        [Parameter(Mandatory)]
        [System.Collections.IDictionary] $Referent
    )

    if (-not $Plan.Original) { return }
    $followUp = (Get-LambekLexicon -Language $Language).FollowUp
    $asked = ConvertTo-LambekRequest -Text $Plan.Original -Language $Language
    $typed = (Get-LambekGrammarLexicon -Language $Language).Words
    $noun = ''
    for ($i = 1; $i -lt @($asked.Words).Count -and -not $noun; $i++) {
        $word = "$(@($asked.Words)[$i])"
        if ($word -notmatch '^_' -and $typed.ContainsKey($word) -and 'o' -in @($typed[$word])) { $noun = "$(@($asked.Tokens)[$i])" }
    }
    if (-not $noun) { return }

    # The message with nothing but its verb, the noun and its own values: the pronoun and the words that add nothing left out
    $kept = @((ConvertTo-LambekNormalizedText -Text $Text) -split '[^\p{L}\p{N}]+' | Where-Object { $_ })
    if (@($kept | Where-Object { $_ -in @($followUp['Pronouns']) }).Count -ne 1) { return }
    $verb = @($kept | Where-Object { $_ -notin @($followUp['Pronouns']) -and $_ -notin @($followUp['Filler']) })
    if ($verb.Count -ne 1) { return }
    $read = New-LambekPlan -Text "$($verb[0]) $noun"
    $steps = @($read.Steps)
    if ($steps.Count -ne 1 -or -not $steps[0].Action -or $steps[0].Status -notin 'Ready', 'NeedsInput') { return }

    $names = @((Get-LambekAction -Id $steps[0].Action).Action.Parameters | ForEach-Object { $_.Name })
    try {
        foreach ($name in $Referent.Keys) {
            $target = $(if ($name -eq 'Path' -and 'Path' -notin $names) { 'Source' } elseif ($name -eq 'Source' -and 'Source' -notin $names) { 'Path' } else { $name })
            # (a value the action cannot take would be lost: the message is left as it was read)
            if ($target -notin $names) { return }
            $read = Set-LambekPlanParameter -Plan $read -Step 1 -Name $target -Value (Format-LambekValue -Value $Referent[$name])
        }
    }
    catch { Write-Verbose "The values of the plan do not fit: $($_.Exception.Message)"; return }
    if ($read.Status -eq 'Ready') { return $read }
}
