function Resolve-LambekProblem {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Text
    )

    # A problem told in words, solved and checked. Two kinds, read with the small words of each language:
    #   quantities: "Marie a 2 ans de plus que Paul. A eux deux, ils ont 30 ans. Quel age a Marie ?" becomes equations,
    #   solved exactly; every value said is put back in every equation before it is said;
    #   places in a row: "Alice n'est pas a cote de Bob. Chloe est a gauche d'Alice. Qui est au milieu ?" is answered by
    #   trying every order, and keeping the ones that keep every condition.
    # What is told without a question is kept for the rest of the conversation. Anything else is left to the rest of
    # Lambek: every sentence of the message must read as part of the problem, or nothing is taken
    $store = Get-LambekProblemStore
    $trigger = Get-LambekProblemTrigger
    if (-not $trigger.Problem.IsMatch($Text) -and -not ($store.Count -gt 0 -and $trigger.Question.IsMatch($Text))) { return $null }

    $language = Get-LambekLanguage -Tokens @(Get-LambekLanguageToken -Text $Text)
    $dialogue = (Get-LambekLexicon -Language $language).Dialogue
    if (-not $dialogue -or -not $dialogue['Problems']) { return $null }
    $problems = $dialogue['Problems']

    $items = [System.Collections.Generic.List[object]]::new()
    foreach ($sentence in Split-LambekProblemSentence -Text $Text -Language $language) {
        $read = Read-LambekPlaceSentence -Sentence $sentence.Text -Question:$sentence.Question -Language $language
        if (-not $read) { $read = Read-LambekQuantitySentence -Sentence $sentence.Text -Question:$sentence.Question -Language $language }
        if (-not $read) { return $null }
        $read | Add-Member -NotePropertyName Original -NotePropertyValue $sentence.Original -Force
        $items.Add($read)
    }
    $places = @($items | Where-Object { $_.Kind -in 'setup', 'place', 'placequestion' })
    if ($places.Count -gt 0 -and $places.Count -ne $items.Count) { return $null }
    if ($places.Count -gt 0) { return Resolve-LambekPlaceProblem -Items $items.ToArray() -Language $language -Problems $problems }
    return Resolve-LambekQuantityProblem -Items $items.ToArray() -Language $language -Problems $problems
}
