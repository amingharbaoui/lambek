function Get-LambekCategoryVocabulary {
    param([string] $Language)

    # The words and shapes of general rules in a language, with their patterns read once
    if ($null -eq $script:CategoryWords) { $script:CategoryWords = @{} }
    if ($script:CategoryWords.ContainsKey($Language)) { return $script:CategoryWords[$Language] }
    $dialogue = (Get-LambekLexicon -Language $Language).Dialogue
    $words = $null
    if ($dialogue -and $dialogue['Categories']) {
        $data = $dialogue['Categories']
        $options = [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant
        $rules = {
            param($list)
            # ("fait partie des chats" says what "est un chat" says, with the name of the kind in the plural)
            @(foreach ($rule in @($list)) {
                    if (-not $rule) { continue }
                    $kind = "$($rule[0])"
                    $member = $kind.EndsWith('member')
                    if ($member) { $kind = @{ ismember = 'is'; isnotmember = 'isnot'; askmember = 'askis' }[$kind] }
                    [pscustomobject]@{ Kind = $kind; Member = $member; Regex = [regex]::new("$($rule[1])", $options) }
                })
        }
        $words = [pscustomobject]@{
            Statements = & $rules $data['Statements']
            Listener   = & $rules $data['Listener']
            Questions  = & $rules $data['Questions']
            # (what is only imagined: "et si Tweety etait un pingouin", "would he fly")
            Imagined   = $(if ($data['Imagine']) { & $rules $data['Imagine']['Statements'] } else { @() })
            Wondered   = $(if ($data['Imagine']) { & $rules $data['Imagine']['Questions'] } else { @() })
            Data       = $data
        }
    }
    $script:CategoryWords[$Language] = $words
    return $words
}
