function Get-LambekCategorySaid {
    param([pscustomobject] $Fact, [string] $Register = 'vous')

    # A general rule told, said back from the other side ("tous les chats de votre soeur sont noirs"), kept only when
    # reading it again gives the same; nothing otherwise (it is then quoted as it was told)
    $sentence = ConvertTo-LambekOtherSide -Text "$($Fact.Text)" -Language "$($Fact.Language)" -Register $Register
    if (-not $sentence) { return $null }
    $plain = { param($text) (((("$text".Trim()) -replace '[.!;]+\s*$', '') -replace ',', ' ') -replace '\s+', ' ').Trim() }
    $told = Read-LambekCategorySentence -Sentence (& $plain $Fact.Text) -Language "$($Fact.Language)"
    $again = Read-LambekCategorySentence -Sentence (& $plain $sentence) -Language "$($Fact.Language)" -Listener
    if (-not $told -or -not $again -or (Get-LambekCategorySignature -Item $told) -cne (Get-LambekCategorySignature -Item $again)) { return $null }
    return $sentence
}
