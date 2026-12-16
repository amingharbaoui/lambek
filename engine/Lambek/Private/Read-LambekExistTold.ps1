function Read-LambekExistTold {
    param([pscustomobject] $Sentence, [string[]] $Tokens, [object[]] $Exists, [string] $Language)

    # "il y a 3 chats": the words that say it is there, first, then how many, then the thing, one or two words
    foreach ($exist in @($Exists | Sort-Object { -$_.Count })) {
        if ($Tokens.Count -lt $exist.Count + 2) { continue }
        if ((@($Tokens[0..($exist.Count - 1)]) -join ' ') -ne ($exist -join ' ')) { continue }
        $rest = @($Tokens | Select-Object -Skip $exist.Count) -join ' '
        $digits = [LambekNumberWords]::Digitize($rest, $Language)
        $match = [regex]::Match("$digits", '^(\d+)\s+(\p{L}+(?:\s\p{L}+)?)$')
        if (-not $match.Success) { continue }
        # (the thing as it was written: "Katzen")
        $thing = $match.Groups[2].Value
        $count = @($thing -split ' ').Count
        $written = @([regex]::Matches("$($Sentence.Text)", '\p{L}+') | ForEach-Object { $_.Value })
        if ($written.Count -ge $count -and (ConvertTo-LambekNormalizedText -Text (@($written | Select-Object -Last $count) -join ' ')) -eq $thing) { $thing = @($written | Select-Object -Last $count) -join ' ' }
        return [pscustomobject]@{ Number = [int] $match.Groups[1].Value; Thing = $thing }
    }
    # "il n'y a pas de chat", "there are no cats", "es gibt keine Katzen", "no hay gatos", "er zijn geen katten": the
    # same said with the words that say not (Dialogue.General.Negations and Not, and the words of logic that say none,
    # "kein", "geen", "aucun"), and no number: none of the thing. The words the negation puts before the thing ("de",
    # "d'") are left out with it; a sentence with only those, and no word that says not, is not read so
    $general = (Get-LambekLexicon -Language $Language).Dialogue['General']
    $logic = Get-LambekLogicWord -Language $Language
    $nots = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($word in @(@($general['Negations']) + @($general['Not']))) { if ($word) { [void] $nots.Add((ConvertTo-LambekNormalizedText -Text "$word")) } }
    if ($logic -and $logic.Kinds) { foreach ($key in @($logic.Kinds.Keys)) { if ("$($logic.Kinds[$key])" -eq 'no') { [void] $nots.Add((ConvertTo-LambekNormalizedText -Text "$key")) } } }
    $before = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    if ($logic -and $logic.Negated) { [void] $before.Add((ConvertTo-LambekNormalizedText -Text "$($logic.Negated)")) }
    if ($logic -and $logic.Elided) { foreach ($key in @($logic.Elided.Keys)) { [void] $before.Add((ConvertTo-LambekNormalizedText -Text ("$($logic.Elided[$key])" -replace "['\u2019]", ''))) } }
    $kept = [string[]] @($Tokens | Where-Object { -not $nots.Contains($_) -and -not $before.Contains($_) })
    if ($kept.Count -eq $Tokens.Count -or @($Tokens | Where-Object { $nots.Contains($_) }).Count -eq 0) { return $null }
    foreach ($exist in @($Exists | Sort-Object { -$_.Count })) {
        if ($kept.Count -lt $exist.Count + 1 -or $kept.Count -gt $exist.Count + 2) { continue }
        if ((@($kept[0..($exist.Count - 1)]) -join ' ') -ne ($exist -join ' ')) { continue }
        $words = @($kept | Select-Object -Skip $exist.Count)
        if (@($words | Where-Object { $_ -notmatch '^\p{L}+$' }).Count -gt 0) { continue }
        if ("$([LambekNumberWords]::Digitize(($words -join ' '), $Language))" -match '\d') { continue }
        # (the thing as it was written, the last words of the sentence: "Katzen", "chat")
        $thing = $words -join ' '
        $written = @([regex]::Matches("$($Sentence.Text)", '\p{L}+') | ForEach-Object { $_.Value })
        if ($written.Count -ge $words.Count -and (ConvertTo-LambekNormalizedText -Text (@($written | Select-Object -Last $words.Count) -join ' ')) -eq $thing) { $thing = @($written | Select-Object -Last $words.Count) -join ' ' }
        return [pscustomobject]@{ Number = 0; Thing = $thing }
    }
    return $null
}
