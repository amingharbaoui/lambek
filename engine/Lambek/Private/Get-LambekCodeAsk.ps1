function Get-LambekCodeAsk {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Text
    )

    # The words that ask for code, in every language: the question may come in another one than the plan
    $allowed = [System.Collections.Generic.HashSet[string]]::new()
    $makes = [System.Collections.Generic.HashSet[string]]::new()
    $these = [System.Collections.Generic.HashSet[string]]::new()
    $thats = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($language in Get-LambekAvailableLanguage) {
        $lexicon = Get-LambekLexicon -Language $language
        $followUp = $lexicon.FollowUp
        foreach ($word in @($followUp['Export']) + @($followUp['Filler']) + @($lexicon.StopWords)) { if ($word) { [void] $allowed.Add($word) } }
        foreach ($word in @($followUp['ExportMake'])) { if ($word) { [void] $makes.Add($word) } }
        foreach ($word in @($followUp['ExportThis'])) { if ($word) { [void] $these.Add($word) } }
        foreach ($word in @($followUp['ExportThat'])) { if ($word) { [void] $thats.Add($word) } }
    }

    # "C#" and "Node.js" are one word each
    $plain = $Text -replace '(?i)(?<![\w#])c\s?#(?![\w#])|\bc[- ]sharp\b', 'csharp'
    $plain = $plain -replace '(?i)\bnode\.js\b', 'node'

    # Form 1, the whole task in one sentence: "<make> a <language> script <that> <task>".
    # The words before the first "that" after the language only ask for code; what follows is the task
    $named = $null
    $inner = $null
    $innerLanguage = $null
    foreach ($piece in [regex]::Matches($plain, '[\p{L}\p{N}_#]+')) {
        $word = ConvertTo-LambekNormalizedText -Text $piece.Value
        if (-not $named) {
            if (Resolve-LambekCodeLanguage -Name $word) { $named = $piece }
            continue
        }
        if (-not $thats.Contains($word)) { continue }
        $head = $plain.Substring(0, $piece.Index)
        $rest = $plain.Substring($piece.Index + $piece.Length).Trim()
        $language = Get-LambekCodeAskLanguage -Text $head -Allowed $allowed -Makes $makes -These $these -Lone
        if ($language -and $rest -match '\p{L}') {
            $inner = $rest
            $innerLanguage = $language
        }
        break
    }

    # Form 2, about the plan of the chat: "in python", "show me this in bash"
    $language = Get-LambekCodeAskLanguage -Text $plain -Allowed $allowed -Makes $makes -These $these
    if (-not $language -and -not $inner) { return $null }
    return [pscustomobject]@{ Language = $language; Inner = $inner; InnerLanguage = $innerLanguage }
}
