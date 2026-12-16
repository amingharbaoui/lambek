function ConvertTo-LambekBaseForm {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]] $Tokens,

        [Parameter(Mandatory)]
        [string] $Language,

        # Words of another language in the sentence: token -> its language
        [System.Collections.IDictionary] $Borrowed
    )

    $lexicon = Get-LambekLexicon -Language $Language
    $words = [System.Collections.Generic.List[string]]::new()

    foreach ($token in $Tokens) {
        # A word of another language takes its base form there ("files" in a French sentence is "file")
        if ($Borrowed -and $Borrowed.Contains($token)) {
            $other = Get-LambekLexicon -Language $Borrowed[$token]
            if ($other.BaseForms.ContainsKey($token)) { $words.Add($other.BaseForms[$token]) } else { $words.Add($token) }
            continue
        }
        # Entity tags, stop words, guard words, and known words stay as they are
        $isTag = $token -match '^_[a-z]+_$'
        $isGuard = $token -in $lexicon.Negations -or $token -in $lexicon.Exclusions
        $isKnown = $lexicon.StopWords.Contains($token) -or ($lexicon.Vocabulary.Contains($token) -and -not $lexicon.BaseForms.ContainsKey($token))
        if ($isTag -or $isGuard -or $isKnown) {
            $words.Add($token)
        }
        # Base forms
        elseif ($lexicon.BaseForms.ContainsKey($token)) {
            $words.Add($lexicon.BaseForms[$token])
        }
        # A form of a known word, read in the dictionary ("supprimons": supprimer, "copied": copy)
        elseif ($known = Get-LambekKnownLemma -Token $token -Language $Language -Lexicon $lexicon) {
            $words.Add($known)
        }
        # Plurals
        elseif ($token.Length -gt 4 -and $token.EndsWith('s') -and -not $token.EndsWith('ss')) {
            $words.Add($token.Substring(0, $token.Length - 1))
        }
        else {
            $words.Add($token)
        }
    }

    return $words.ToArray()
}
