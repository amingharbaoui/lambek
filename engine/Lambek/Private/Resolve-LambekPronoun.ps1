function Resolve-LambekPronoun {
    # "Restart it" after "stop the spooler service": the message read again with the thing of the plan in the place of
    # the pronoun ("restart spooler"). The whole sentence is read as any other, with every guard; it is kept only when
    # its action takes that kind of thing there. Nothing otherwise: the message is then read as before
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan,

        [Parameter(Mandatory)]
        [string] $Text,

        [Parameter(Mandatory)]
        [string] $Language,

        # The pronoun that was joined to its verb, when there was one
        [string] $Joined
    )

    $thing = Get-LambekPlanThing -Plan $Plan
    if (-not $thing) { return }
    # (put in the sentence, a value is one name: one that could end its quotes, or its line, and say more is not put)
    if ($thing.Value -match '["\u201C\u201D\u201E\r\n]') { return }
    $followUp = (Get-LambekLexicon -Language $Language).FollowUp
    $pronouns = @($followUp['Pronouns'])
    $small = @($followUp['Filler']) + @($followUp['Again'] | ForEach-Object { "$_" -split ' ' } | Where-Object { $_ })
    $model = Get-LambekFormModel -Language $Language

    $words = @([regex]::Matches($Text, '(?<![\p{L}\p{N}\\/.:])\p{L}+(?![\p{L}\p{N}\\/:])'))
    for ($i = 1; $i -lt $words.Count; $i++) {
        $word = ConvertTo-LambekNormalizedText -Text $words[$i].Value
        if ($word -notin $pronouns -or (Test-LambekPointingWord -Word $word -Language $Language)) { continue }
        # ("le" of "arrete le service" is an article: a word that may be one is the pronoun only when it is joined to
        # the verb, or when nothing it could belong to follows)
        $glued = $words[$i].Index -gt 0 -and $Text[$words[$i].Index - 1] -eq '-'
        $article = -not $model -or @($model.Tags[$word] | Where-Object { $_ -like 'DET|*' }).Count -gt 0
        $rest = $Text.Substring($words[$i].Index + $words[$i].Length)
        $after = @((ConvertTo-LambekNormalizedText -Text $rest) -split '[^\p{L}\p{N}]+' | Where-Object { $_ -and $_ -notin $small })
        if ($article -and -not $glued -and $word -ne $Joined -and $after.Count -gt 0) { continue }

        $value = $(if ($thing.Value -match '\s') { "`"$($thing.Value)`"" } else { $thing.Value })
        $start = $(if ($glued) { $words[$i].Index - 1 } else { $words[$i].Index })
        $before = $Text.Substring(0, $start).TrimEnd()
        $verbBefore = Test-LambekActionVerb -Word "$(@((ConvertTo-LambekRequest -Text $before -Language $Language).Words)[-1])"
        # ("start it again": doing it again is doing it)
        foreach ($again in @($followUp['Again'])) {
            if ($again) { $rest = $rest -replace "(?i)^\s+$([regex]::Escape($again).Replace('\ ', '\s+'))(?=\s*[.!]*\s*$)", '' }
        }
        $read = New-LambekPlan -Text "$before $value$rest"
        $steps = @($read.Steps)
        if ($steps.Count -ne 1 -or -not $steps[0].Action -or $steps[0].Status -notin 'Ready', 'NeedsInput') { return }
        $action = (Get-LambekAction -Id $steps[0].Action).Action
        $taken = @($action.Parameters | Where-Object { $steps[0].Parameters.Contains($_.Name) -and "$(Format-LambekValue -Value $steps[0].Parameters[$_.Name])" -eq $thing.Value })
        # (said of the verb itself, a folder is the thing, never what is in it: "delete it" is not "delete the files in it")
        $fits = @($taken | Where-Object { $thing.Type -in @($_['Entities']) -and ($thing.Type -ne 'path' -or -not $verbBefore -or 'filename' -in @($_['Entities'])) })
        if ($fits.Count -eq 1) { return $read }
        return
    }
}
