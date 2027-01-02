function Test-LambekFolderSaid {
    # Whether a request says which folder by a word Lambek could not turn into one ("in the zork folder", "dans le
    # dossier zork"): the noun of a folder in a place, with a word beside it that is no small word. What is listed must
    # then not be the files of every folder: which one is asked
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Request
    )

    $language = $Request.Language
    $nouns = Get-LambekNamingNoun -Language $language
    $lexicon = Get-LambekLexicon -Language $language
    $dictionary = Get-LambekDictionary -Language $language
    $vocabulary = Get-LambekCategoryVocabulary -Language $language
    $places = @(Get-LambekPlaceWord -Language $language) + @(if ($vocabulary) { $vocabulary.Data['Of'] })
    $tokens = @($Request.Tokens)
    for ($i = 1; $i -lt $tokens.Count; $i++) {
        $noun = "$($tokens[$i])"
        $base = @(ConvertTo-LambekBaseForm -Tokens @($noun) -Language $language)[0]
        if ($nouns[$noun] -ne 'Directory' -and $nouns["$base"] -ne 'Directory') { continue }
        $before = @($tokens[([math]::Max(0, $i - 3))..($i - 1)])
        if (@($before | Where-Object { $_ -in $places }).Count -eq 0) { continue }
        # (the word beside it: right after, or between the place word and the noun)
        $from = [array]::FindLastIndex([object[]] $before, [Predicate[object]] { param($word) $word -in $places })
        $beside = @($before | Select-Object -Skip ($from + 1)) + @($tokens | Select-Object -Skip ($i + 1) -First 1)
        foreach ($word in @($beside | Where-Object { $_ -and "$_" -ne '_path_' -and -not $lexicon.StopWords.Contains("$_") })) {
            # ("the current directory", "el directorio actual": an adjective names no folder)
            if ("$word" -notmatch '^_' -and $dictionary -and @($dictionary.Lemmas("$word", $language) | Where-Object { $_.Pos -eq 'a' }).Count -gt 0) { continue }
            return $true
        }
    }
    return $false
}
