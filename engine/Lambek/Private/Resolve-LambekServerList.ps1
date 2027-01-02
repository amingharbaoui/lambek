function Resolve-LambekServerList {
    # "quels sont mes serveurs ?", "list my servers", "combien de serveurs j'ai ?": the servers of the inventory, by their
    # names. Only when every other word is a small one, the verb to have, or the verb of an action that shows
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text
    )

    if ($Text.Length -gt 80) { return $null }
    $words = @([regex]::Matches($Text, "[\p{L}\p{N}]+") | ForEach-Object { [LambekDictionary]::Normalize($_.Value) })
    if ($words.Count -lt 2 -or $words.Count -gt 10) { return $null }
    # (the word for servers first, in any language: it costs nothing when it is not there)
    $languages = @(Get-LambekAvailableLanguage | Where-Object { $serverWords = Get-LambekServerWord -Language $_; @($words | Where-Object { $serverWords.Contains($_) -or $serverWords.Contains(($_ -replace '(?:es|e?rs|s|i|n)$', '')) -or $serverWords.Contains(($_ -replace 's$', '')) }).Count -gt 0 })
    if ($languages.Count -eq 0) { return $null }
    $language = Get-LambekLanguage -Tokens @(Get-LambekLanguageToken -Text $Text) -Text $Text
    if ($language -notin $languages) { return $null }
    $lexicon = Get-LambekLexicon -Language $language
    $model = Get-LambekFormModel -Language $language
    if (-not $model) { return $null }

    $server = Get-LambekServerWord -Language $language
    $asked = $Text.TrimEnd().EndsWith('?')
    $named = $false
    $have = @(if ($lexicon.Dialogue -and $lexicon.Dialogue['General'] -and $lexicon.Dialogue['General']['Logic']) { $lexicon.Dialogue['General']['Logic']['static'] })
    $asking = @(@($lexicon.Interrogatives) + @($lexicon.HowMany | ForEach-Object { "$_" -split ' ' }))
    foreach ($token in $model.ReadText($Text)) {
        if ("$($token.Upos)" -in 'PUNCT', 'SYM') { continue }
        $form = (ConvertTo-LambekNormalizedText -Text "$($token.Form)").Trim("'", [char] 0x2019)
        $lemma = ConvertTo-LambekNormalizedText -Text "$($token.Lemma)"
        $base = @(ConvertTo-LambekBaseForm -Tokens @($form) -Language $language)[0]
        if ($server.Contains($form) -or $server.Contains($lemma)) { $named = $true; continue }
        if ($form -in $asking -or "|$($token.Feats)|" -match '\|PronType=Int\|') { $asked = $true; continue }
        if ($lexicon.StopWords.Contains($form) -or "$($token.Upos)" -in 'DET', 'PRON', 'AUX', 'ADP') { continue }
        if ("verb:$lemma" -in $have) { continue }
        if (@($script:Packs.Values | ForEach-Object { $_.Actions } | Where-Object { $_.Risk -eq 'low' -and @($_.Writes).Count -eq 0 -and ($base -in $_.Verbs -or $lemma -in $_.Verbs) }).Count -gt 0) { $asked = $true; continue }
        return $null
    }
    if (-not $named -or -not $asked) { return $null }
    $servers = @(if (Test-Path -LiteralPath $script:Inventory.Path -PathType Leaf) { Read-LambekInventory -Path $script:Inventory.Path })
    $answer = $lexicon.Answer
    $reply = $(if ($servers.Count -gt 0) { $answer.Servers -f (Join-LambekServerName -Names @($servers.Name) -And $answer.And) } else { $answer.NoServer })
    return ConvertTo-LambekReplyPlan -Text $Text -Language $language -Reply $reply -Spoken
}
