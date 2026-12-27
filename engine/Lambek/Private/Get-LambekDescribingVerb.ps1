function Get-LambekDescribingVerb {
    # The places of the verbs that only say where the things before them are: a participle right after its noun, of a
    # verb that names the action of the order again ("show the files listed in C:\Temp", "located in C:\Temp"). It asks
    # for nothing: the files listed in a folder are the files in it. "Show the files validated yesterday" says something
    # else, and keeps its verb. Only in an order that reads: "delete the files listed in C:\Temp\names" may well mean
    # the ones that file names, and is never read as deleting what is there. Nor
    # once a file is named: the files listed in names.txt are not names.txt; nor in a question ("which wreck was found
    # in the lake?"), where it says what was done
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Request
    )

    $words = @($Request.Words)
    $tokens = @($Request.Tokens)
    if ($words.Count -lt 3 -or $tokens.Count -ne $words.Count -or -not $Request.Original) { return }

    # The actions a word names, when every one of them only reads (creating is of low risk, but it writes)
    $reading = {
        param($word)
        $actions = @($script:Packs.Values | ForEach-Object { $_.Actions } | Where-Object { $word -in $_.Verbs })
        $changing = @($actions | Where-Object { $_.Risk -ne 'low' -or $_['Output'] -eq 'code' -or @($_['Writes']).Where({ $_ }).Count -gt 0 })
        if ($changing.Count -eq 0) { $actions | ForEach-Object { $_.Id } }
    }
    # (the opening verb is the order)
    $order = @(& $reading $words[0])
    if ($order.Count -eq 0) { return }
    $later = @(for ($i = 2; $i -lt $words.Count; $i++) { if (@(& $reading $words[$i] | Where-Object { $_ -in $order }).Count -gt 0) { $i } })
    if ($later.Count -eq 0) { return }
    foreach ($entity in @($Request.Entities)) {
        if ($entity.Type -eq 'filename' -or ($entity.Type -eq 'path' -and "$(Format-LambekValue -Value $entity.Value)" -match '\.[\p{L}\p{N}]+$')) { return }
    }

    $model = Get-LambekFormModel -Language $Request.Language
    if (-not $model -or "$($Request.Original)".Trim() -match '[?\uFF1F]$') { return }
    $read = @($model.ReadText("$($Request.Original)"))
    # (a question word opens a question, with its mark or without)
    if ($read.Count -eq 0 -or "$($read[0].Upos)" -in 'PRON', 'DET', 'ADV') { return }
    $forms = @($read | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$($_.Form)" })
    foreach ($position in $later) {
        # (found again in the sentence as written, where it is said once)
        $at = [Array]::IndexOf($forms, $tokens[$position])
        if ($at -lt 1 -or [Array]::LastIndexOf($forms, $tokens[$position]) -ne $at) { continue }
        if ($read[$at].Doubt -or "$($read[$at - 1].Upos)" -notin 'NOUN', 'PROPN') { continue }
        $feats = "|$($read[$at].Feats)|"
        if ($feats -match '\|VerbForm=Part\|' -and $feats -notmatch '\|(Tense=Pres|Typo=Yes)\|') { $position }
    }
}
