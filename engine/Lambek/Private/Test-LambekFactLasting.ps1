function Test-LambekFactLasting {
    param([pscustomobject] $Fact)

    # Whether a thing told says what one is, or a rule about every one of a kind: read again as a general rule, or as one
    # being of a kind ("Rex est un chien": a kind after an article). What one is like or does, or how one is, is not
    $text = $(if ($Fact.PSObject.Properties['Text']) { "$($Fact.Text)" } else { '' })
    $language = $(if ($Fact.PSObject.Properties['Language']) { "$($Fact.Language)" } else { '' })
    if (-not $text -or -not $language -or ($Fact.PSObject.Properties['Condition'] -and $Fact.Condition)) { return $false }
    $plain = ((($text.Trim() -replace '[.!;]+\s*$', '') -replace ',', ' ') -replace '\s+', ' ').Trim()
    if ($plain -notmatch "^[\p{L}'\u2019 -]+$") { return $false }
    $read = Read-LambekCategorySentence -Sentence $plain -Language $language
    if (-not $read) { return $false }
    if ($read.Kind -in 'all', 'no', 'some', 'somenot') { return $true }
    if ($read.Kind -notin 'is', 'isnot' -or -not $read.Written) { return $false }
    $articles = @((Get-LambekCategoryVocabulary -Language $language).Data['Articles'] | Where-Object { $_ })
    return (@("$($read.Written.Predicate)".Trim() -split '\s+')[0] -in $articles)
}
