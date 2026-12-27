function Split-LambekWithout {
    # A request with what it asks not to do set apart: "list the files in C:\Temp without deleting them" is "list the
    # files in C:\Temp", and deleting is not to be done. Only when a verb is said after the word that leaves out ("sans",
    # "ohne", "sin": learned, Get-LambekLogicWord); a thing left out ("sans les pdf") stays in the request, where it is a
    # filter or a question. Sure says that every verb is one of an action Lambek knows, and that no file, folder or value
    # is named with it: anything else ("sans demander") is never taken for understood
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string] $Text
    )

    if ($Text -match '["\u00AB\u201C\u201E]') { return }
    $language = (ConvertTo-LambekRequest -Text $Text).Language
    $leaves = @((Get-LambekLexicon -Language $language).Exclusions)
    $words = @([regex]::Matches($Text, '(?<![\p{L}\p{N}\\/._:-])\p{L}+'))
    $at = @($words | Where-Object { (ConvertTo-LambekNormalizedText -Text $_.Value) -in $leaves })
    if ($at.Count -ne 1 -or @(Split-LambekClause -Text $Text).Count -ne 1) { return }

    $tail = [regex]::Match($Text.Substring($at[0].Index), '^[^,;!?]*?(?=\s*(?:[,;!?]|\.?\s*$))').Value
    $left = (Split-LambekJoinedPronoun -Text $tail -Language $language).Text
    $model = Get-LambekFormModel -Language $language
    if (-not $model) { return }
    $said = ConvertTo-LambekRequest -Text $left -Language $language
    $tags = @($model.ReadText($left) | Where-Object { "$($_.Upos)" -in 'VERB', 'AUX' -and "|$($_.Feats)|" -match '\|VerbForm=(Inf|Ger|Part)\|' } | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$($_.Form)" })
    $strange = $false
    $verbs = @(for ($i = 1; $i -lt @($said.Words).Count; $i++) {
            $word = "$(@($said.Words)[$i])"
            if (-not (Test-LambekActionVerb -Word $word)) {
                if (@($said.Tokens)[$i] -in $tags) { $strange = $true }
                continue
            }
            # (a noun after its article is a thing: "without the copy", "zonder de kopie")
            if ($i -gt 1 -and @($model.Tags["$(@($said.Tokens)[$i - 1])"] | Where-Object { $_ -like 'DET|*' }).Count -gt 0 -and $i -eq @($said.Words).Count - 1 -and
                @($model.Tags["$(@($said.Tokens)[$i])"] | Where-Object { $_ -like 'NOUN|*' }).Count -gt 0) { continue }
            $word
        })
    if ($verbs.Count -eq 0 -and -not $strange) { return }

    $before = $Text.Substring(0, $at[0].Index).TrimEnd(' ', ',')
    $after = $Text.Substring($at[0].Index + $tail.Length).TrimStart(' ', ',')
    $kept = "$before $after".Trim()
    if ($kept -notmatch '\p{L}') { return }
    $actions = @($script:Packs.Values | ForEach-Object { $_.Actions } | Where-Object { @($_.Verbs | Where-Object { $_ -in $verbs }).Count -gt 0 })
    $sure = -not $strange -and $actions.Count -gt 0 -and @((Get-LambekEntity -Text $left).Entities).Count -eq 0
    [pscustomobject]@{ Text = $kept; Said = $tail; Language = $language; Actions = $actions; Sure = $sure }
}
