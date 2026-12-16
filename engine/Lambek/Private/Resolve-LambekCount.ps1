function Resolve-LambekCount {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Text
    )

    # How many of a kind are so, exactly: "au moins trois chats sont noirs" -> "au moins deux chats sont-ils noirs ?"
    # yes; "au plus deux chats sont noirs" -> "au moins trois chats sont-ils noirs ?" no. At least so many of a kind
    # being so are at least as many of any wider kind, being anything wider ("au moins trois chats noirs dorment" ->
    # "au moins trois chats dorment"); at most so many of a kind being so are at most as many of any narrower kind,
    # being anything narrower. What is wider is what the rules told say ("tous les siamois sont des chats") or a part
    # of what is said ("chats noirs" is narrower than "chats"). Read by the tags and the words learned to say how many
    # (Read-LambekCategoryTagged -Counting); a message of things told is taken only when one says at most so many
    # (the rest is read as "certains" by the reasoning on kinds); a question, only alone
    if ($Text -notmatch '\p{L}') { return $null }
    $detected = Get-LambekLanguage -Tokens @(Get-LambekLanguageToken -Text $Text) -Text $Text -Forms -Letters
    $languages = @(@($detected) + @(Get-LambekAvailableLanguage | Where-Object { $_ -ne $detected } | Sort-Object))
    foreach ($language in $languages) {
        $dialogue = (Get-LambekLexicon -Language $language).Dialogue
        if (-not $dialogue -or -not $dialogue['General'] -or -not $dialogue['General'].Contains('Counting')) { continue }
        $sentences = @(Split-LambekCategorySentence -Text $Text -Language $language)
        if ($sentences.Count -eq 0) { continue }
        $items = @(foreach ($sentence in $sentences) {
                $item = Read-LambekCategoryTagged -Sentence $sentence.Text -Language $language -Question:$sentence.Question -Counting
                if (-not $item -or -not $item.PSObject.Properties['Count']) { break }
                [pscustomobject]@{ Sentence = $sentence; Item = $item }
            })
        if ($items.Count -ne $sentences.Count) { continue }
        $asks = @($items | Where-Object { $_.Item.Kind -eq 'askcount' })
        if ($asks.Count -eq 1 -and $items.Count -eq 1) { return Resolve-LambekCountQuestion -Ask $asks[0] -Language $language }
        if ($asks.Count -eq 0 -and @($items | Where-Object { $_.Item.Kind -eq 'count' }).Count -gt 0) { return Resolve-LambekCountTold -Items $items -Language $language }
        return $null
    }
    return $null
}
