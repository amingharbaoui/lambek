function Resolve-LambekComparison {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Text
    )

    # One compared with another, and what follows of it, exactly: "Rex est plus grand que Max", "Max est plus grand que
    # Tom", "Rex est-il plus grand que Tom ?" -> yes, and why; "Tom est-il plus grand que Rex ?" -> no, and why. Being
    # more of something than another goes on (what is more than one that is more than a third is more than the third)
    # and never back (what is more than another is not less than it). Read by the tags of the forms model of each
    # language and the words it learned for "more", "less" and "than" (Dialogue.General.Comparing); every
    # sentence of the message must read as one, or nothing is taken
    if ($Text -notmatch '\p{L}') { return $null }
    $detected = Get-LambekLanguage -Tokens @(Get-LambekLanguageToken -Text $Text) -Text $Text -Forms -Letters
    $languages = @(@($detected) + @(Get-LambekAvailableLanguage | Where-Object { $_ -ne $detected } | Sort-Object))
    foreach ($language in $languages) {
        if (-not (Get-LambekComparisonWord -Language $language)) { continue }
        if (-not (Test-LambekComparisonSaid -Text $Text -Language $language)) { continue }
        $sentences = @(Split-LambekCategorySentence -Text $Text -Language $language)
        if ($sentences.Count -eq 0) { continue }
        $items = [System.Collections.Generic.List[object]]::new()
        $read = 0
        foreach ($sentence in $sentences) {
            # (read with its commas when they are all it has more: "Rex, Max et Paul" are three)
            $words = $sentence.Text
            $marked = (("$($sentence.Original)" -replace '[.!?;]+\s*$', '') -replace "^[\p{Po}-['\u2019]]+", '').Trim()
            if ($marked -match ',' -and (($marked -replace ',', ' ') -replace '\s+', ' ').Trim() -ceq $words) { $words = $marked }
            $correction = [bool] ($sentence.PSObject.Properties['Correcting'] -and $sentence.Correcting)
            $pairs = @(Read-LambekComparison -Sentence $words -Language $language -Question:$sentence.Question -Told:$correction | Where-Object { $_ })
            if ($pairs.Count -eq 0) { break }
            foreach ($pair in $pairs) { $items.Add([pscustomobject]@{ Sentence = $sentence; Item = $pair }) }
            $read++
        }
        if ($read -ne $sentences.Count) { continue }
        $items = $items.ToArray()
        return Resolve-LambekComparisonMessage -Items $items -Language $language
    }
    return Resolve-LambekComparisonDegree -Text $Text
}
