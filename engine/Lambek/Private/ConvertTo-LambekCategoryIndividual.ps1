function ConvertTo-LambekCategoryIndividual {
    param([string] $Text, [string] $Language, [switch] $Listener, [hashtable] $Lemmas)

    # The one a sentence is about: the user ("je"; "vous" when Lambek says it), a name ("Minou", "Jean Dupont"),
    # or someone said with whose or which it is ("ma soeur", "le chat"). A pronoun, or something said with "un", is none
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $general = (Get-LambekLexicon -Language $Language).Dialogue['General']
    $written = $Text.Trim()
    $plain = (ConvertTo-LambekNormalizedText -Text $written).Trim()
    $me = @($data['Speaker']); $you = @($data['Addressee'])
    if ($Listener) { $me, $you = $you, $me }
    if ($plain -in $me) { return [pscustomobject]@{ Key = 'speaker'; Written = $written } }
    if ($plain -in $you) { return $null }
    $small = @($general['Determiners']) + @($general['Pronouns']) + @($general['Speakers']) + @($general['Addressee']) + @($data['Articles'])
    $tokens = @(Get-LambekCategoryToken -Text $written)
    if ($tokens.Count -eq 0) { return $null }
    if ($written -cmatch '^\p{Lu}[\p{L}-]*(?: \p{Lu}[\p{L}-]*){0,2}$' -and $tokens[0] -notin $small) {
        return [pscustomobject]@{ Key = "name:$($tokens -join ' ')"; Written = $written }
    }
    if ($tokens.Count -lt 2 -or $tokens.Count -gt 4) { return $null }
    if ($tokens[0] -notin @($general['Owners']) -and $tokens[0] -notin @($data['Definite'])) { return $null }
    # (an article may come before whose it is: "il mio cane", "o meu cao")
    $rest = @($tokens | Select-Object -Skip 1)
    if ($tokens[0] -in @($data['Definite']) -and $rest.Count -gt 1 -and $rest[0] -in @($general['Owners'])) { $rest = @($rest | Select-Object -Skip 1) }
    foreach ($token in $rest) { if (-not (Get-LambekCategoryLemma -Word $token -Language $Language) -and -not ($Lemmas -and $Lemmas.ContainsKey($token))) { return $null } }
    $key = @(foreach ($token in $tokens) { if ($token -in @($general['Owners'])) { '@' } elseif ($token -notin @($data['Definite'])) { $token } })
    return [pscustomobject]@{ Key = "the:$($key -join ' ')"; Written = $written }
}
