function Resolve-LambekOwnFile {
    # "cherche mon cv", "find my cv", "ou est mon cv ?": something of the user's own, looked for by its name, with no word
    # that says it is a file. It is read so only when a file with that name is there, in the folders Lambek was given:
    # else the message is about something else ("find my phone"), and is left to the other readers
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text
    )

    if ($env:LAMBEK_ACCESS -eq 'open' -or $Text.Length -gt 80) { return $null }
    $language = (ConvertTo-LambekRequest -Text $Text).Language
    $finder = Get-LambekFinder -Language $language
    $model = Get-LambekFormModel -Language $language
    if (-not $finder -or -not $model) { return $null }

    # The verb (or where, then is), the possessive of the one who speaks, and one word
    $read = @($model.ReadText($Text) | Where-Object { "$($_.Upos)" -ne 'PUNCT' })
    if ($read.Count -notin 3, 4) { return $null }
    $owner = "|$($read[-2].Feats)|"
    if ($owner -notmatch '\|Poss=Yes\|' -or $owner -notmatch '\|Person(?:\[psor\])?=1\|') { return $null }
    $first = ConvertTo-LambekNormalizedText -Text "$($read[0].Form)"
    if ($read.Count -eq 3) {
        if (@(ConvertTo-LambekBaseForm -Tokens @($first) -Language $language)[0] -notin $finder.Verbs) { return $null }
    }
    else {
        $dialogue = (Get-LambekLexicon -Language $language).Dialogue
        $where = @(if ($dialogue -and $dialogue['General']) { $dialogue['General']['Where'] })
        if ($first -notin $where -or "$($read[1].Upos)" -notin 'AUX', 'VERB') { return $null }
    }
    $name = "$($read[-1].Form)"
    if ($name -notmatch '^[\p{L}\p{N}_-]+$' -or (Test-LambekPackThing -Word $name -Language $language)) { return $null }
    if (@(Find-LambekNamed -Name $name -Part).Count -eq 0 -or (Test-LambekToldWord -Word $name -Language $language)) { return $null }

    $plan = New-LambekPlan -Text "$($finder.Verbs[0]) $($finder.Noun) `"$name`"" -NoRecall -Bare
    if ($plan.Status -ne 'Ready' -or @($plan.Steps).Count -ne 1 -or $plan.Steps[0].Action -ne $finder.Action) { return $null }
    $plan.Original = $Text
    return $plan
}
