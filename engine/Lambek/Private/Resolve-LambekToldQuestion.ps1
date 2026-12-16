function Resolve-LambekToldQuestion {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Text
    )

    # Two questions about what was told that the grammar of a sentence does not read as they stand:
    # "pourquoi ?" alone, about the answer just given, and "combien de chats avons-nous ?", a number to work out
    if ($null -eq $script:ToldQuestionWords) {
        $script:ToldQuestionWords = [pscustomobject]@{ Why = @{}; HowMany = [System.Collections.Generic.List[string]]::new() }
        foreach ($language in Get-LambekAvailableLanguage) {
            $dialogue = (Get-LambekLexicon -Language $language).Dialogue
            if (-not $dialogue -or -not $dialogue['General']) { continue }
            foreach ($phrase in @($dialogue['General']['WhyAlone'])) { if ($phrase) { $script:ToldQuestionWords.Why[(ConvertTo-LambekNormalizedText -Text "$phrase")] = $language } }
            foreach ($phrase in @($dialogue['General']['HowMany'])) { if ($phrase) { $script:ToldQuestionWords.HowMany.Add((ConvertTo-LambekNormalizedText -Text "$phrase")) } }
        }
    }
    $plain = ((ConvertTo-LambekNormalizedText -Text $Text) -replace '[^\p{L}\p{N}\s]', ' ' -replace '\s+', ' ').Trim()
    # ("pourquoi ?" with no answer of this kind just before is about something else: the plan in progress, said elsewhere)
    if ($script:ToldQuestionWords.Why.ContainsKey($plain) -and (Get-LambekLastProof)) {
        return [pscustomobject]@{ Language = $script:ToldQuestionWords.Why[$plain]; Asked = [pscustomobject]@{ Kind = 'why'; All = $false; Actions = @() } }
    }
    if (@($script:ToldQuestionWords.HowMany | Where-Object { " $plain ".Contains(" $_ ") }).Count -eq 0) { return $null }
    $request = ConvertTo-LambekRequest -Text $Text
    $asked = Get-LambekCountQuestion -Request $request
    # "combien de chats ai-je ?", "combien ai-je de chats ?": the verb said before its pronoun, put back in its plain
    # order by the rewrites of the language ("combien de chats j'ai ?"), the ones its problems of quantities use, when
    # the question does not read as it was said
    $problems = (Get-LambekLexicon -Language $request.Language).Dialogue['Problems']
    if (-not $asked -and $problems -and @($problems['Rewrite']).Count -gt 0) {
        $plainText = $Text
        foreach ($rule in @($problems['Rewrite'])) { $plainText = [regex]::Replace($plainText, $rule[0], $rule[1]) }
        if ($plainText -ne $Text) {
            $request = ConvertTo-LambekRequest -Text $plainText -Language $request.Language
            $asked = Get-LambekCountQuestion -Request $request
        }
    }
    if (-not $asked) { return $null }
    return [pscustomobject]@{ Language = $request.Language; Asked = $asked }
}
