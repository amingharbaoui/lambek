function Resolve-LambekRecall {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Text
    )

    # "comme la derniere fois", "like last time": which phrase, in which language
    $normalized = " $((ConvertTo-LambekNormalizedText -Text $Text) -replace '[^\p{L}\p{N}]+', ' ') "
    $languages = @(Get-LambekAvailableLanguage)
    # (a phrase is not said when a word of it, as typed with its accents, is one its language never writes and another
    # language does: "repete" is Portuguese for "again", but "repete la chanson" typed with its two accents is French)
    $writtenElsewhere = {
        param([string] $Phrase, [string] $Language)
        $pattern = (ConvertTo-LambekWordPattern -Names @($Phrase)) -replace '\\s\+', '[\s''\u2019-]+'
        $typed = [regex]::Match($Text, "(?i)(?<![\p{L}\p{N}])$pattern(?![\p{L}\p{N}])").Value
        foreach ($word in @([regex]::Matches($typed.Normalize([Text.NormalizationForm]::FormC).ToLowerInvariant(), '\p{L}+') | ForEach-Object Value)) {
            if ($word -match '^[a-z]+$') { continue }
            $own = Get-LambekFormModel -Language $Language
            if (-not $own -or $own.Knows($word)) { continue }
            foreach ($other in $languages) {
                if ($other -eq $Language) { continue }
                $model = Get-LambekFormModel -Language $other
                if ($model -and $model.Knows($word)) { return $true }
            }
        }
        return $false
    }
    $said = $null
    foreach ($language in $languages) {
        foreach ($phrase in (Get-LambekLexicon -Language $language).Again) {
            if ($phrase -and $normalized.Contains(" $phrase ") -and (-not $said -or $phrase.Length -gt $said.Phrase.Length) -and
                -not (& $writtenElsewhere $phrase $language)) {
                $said = [pscustomobject]@{ Phrase = $phrase; Language = $language }
            }
        }
    }
    if (-not $said) { return $null }

    # The rest of the request, as it was typed: "supprime les .tmp" of "supprime les .tmp comme la derniere fois"
    $pattern = ConvertTo-LambekWordPattern -Names @($said.Phrase)
    $pattern = $pattern -replace '\\s\+', '[\s''\u2019-]+'
    $rest = ([regex]::Replace($Text, "(?i)(?<![\p{L}\p{N}])$pattern(?![\p{L}\p{N}])", ' ') -replace '\s+', ' ').Trim(' ', ',', '.', '!', '?', ';')
    $lexicon = Get-LambekLexicon -Language $said.Language
    $meaningful = @((ConvertTo-LambekNormalizedText -Text $rest) -split '[^\p{L}\p{N}]+' | Where-Object { $_ -and -not $lexicon.StopWords.Contains($_) })

    $restPlan = $null
    $structure = @()
    if ($meaningful.Count -gt 0) {
        $restPlan = New-LambekPlan -Text $rest -NoRecall
        $structure = @($restPlan.Steps | Where-Object Action | ForEach-Object Action)
    }

    # The memory that fits: same action when the rest names one, else the closest words, else the most active
    $found = @(Find-LambekMemory -Text $rest -Language $said.Language -Structure $structure -First 20 | Where-Object Kind -EQ 'run')
    if ($structure.Count -gt 0) { $found = @($found | Where-Object { @(($_.Payload | ConvertFrom-Json).Steps | Where-Object { $_.Action -in $structure }).Count -gt 0 }) }
    elseif ($meaningful.Count -gt 0) { $found = @($found | Where-Object { $_.Coverage -gt 0 -or $_.Shape -ge 0.3 }) }
    $best = $found | Select-Object -First 1

    if (-not $best) {
        $plan = $restPlan
        if (-not $plan) { $plan = New-LambekPlan -Text $Text -NoRecall }
        $plan | Add-Member -NotePropertyName Remark -NotePropertyValue $lexicon.Answer.NoMemory -Force
        return $plan
    }

    # The rest names an action: it keeps what it says, the memory gives what it does not say
    $remembered = @(($best.Payload | ConvertFrom-Json -AsHashtable).Steps)
    if ($restPlan -and $structure.Count -gt 0) {
        $plan = $restPlan
        for ($i = 0; $i -lt $plan.Steps.Count; $i++) {
            $step = $plan.Steps[$i]
            $same = @($remembered | Where-Object { $_.Action -eq $step.Action }) | Select-Object -First 1
            if (-not $same) { continue }
            foreach ($name in $same.Parameters.Keys) {
                if ($plan.Steps[$i].Parameters.Contains($name)) { continue }
                try { $plan = Set-LambekPlanParameter -Plan $plan -Step ($i + 1) -Name $name -Value $same.Parameters[$name] }
                catch { Write-Verbose "The remembered $name could not be used: $($_.Exception.Message)" }
            }
        }
    }
    # Else the request remembered, as it was when it ran
    else {
        $plan = New-LambekPlan -Text $best.Text -NoRecall
        for ($i = 0; $i -lt [math]::Min($plan.Steps.Count, $remembered.Count); $i++) {
            if ($plan.Steps[$i].Action -ne $remembered[$i].Action) { continue }
            foreach ($name in $remembered[$i].Parameters.Keys) {
                $value = $remembered[$i].Parameters[$name]
                if ($plan.Steps[$i].Parameters.Contains($name) -and (Format-LambekValue -Value $plan.Steps[$i].Parameters[$name]) -eq $value) { continue }
                try { $plan = Set-LambekPlanParameter -Plan $plan -Step ($i + 1) -Name $name -Value $value }
                catch { Write-Verbose "The remembered $name could not be used: $($_.Exception.Message)" }
            }
        }
    }

    $used = $best.LastUsed.ToLocalTime()
    $when = "$(Format-LambekDay -Day $used -Language $said.Language -Pattern 'd MMMM') $($used.ToString('HH:mm', [cultureinfo]::InvariantCulture))"
    $plan | Add-Member -NotePropertyName Remark -NotePropertyValue ($lexicon.Answer.Recalled -f $when, $best.Text) -Force
    $plan | Add-Member -NotePropertyName Recalled -NotePropertyValue $best.Id -Force
    return $plan
}
