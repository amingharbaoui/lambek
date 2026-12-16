function Resolve-LambekWhy {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Text
    )

    # "pourquoi la route est mouillee ?": what explains a thing told. First what it follows from (a rule told with "si",
    # or a rule about every one, and what makes it hold); else the explanations it could have, each a thing that would
    # make it follow and that nothing told goes against (abduction), the one that would explain the most of what was
    # told first; then the question that would tell them apart. Never a cause that was not told as one
    if ($Text -notmatch '\?\s*$') { return $null }
    $language = Get-LambekLanguage -Tokens @(Get-LambekLanguageToken -Text $Text)
    $dialogue = (Get-LambekLexicon -Language $language).Dialogue
    if (-not $dialogue -or -not $dialogue['Abduction']) { return $null }
    $words = $dialogue['Abduction']
    $plain = (($Text.Trim() -replace '\?\s*$', '') -replace '\s+', ' ').Trim()
    $rest = $null
    foreach ($word in @($words['Words']) | Sort-Object { -"$_".Length }) {
        if ($plain.StartsWith("$word", [System.StringComparison]::OrdinalIgnoreCase)) { $rest = $plain.Substring("$word".Length).Trim(); break }
    }
    if (-not $rest) { return $null }

    $observed = @(Get-LambekWhyStatement -Rest $rest -Language $language)
    if ($observed.Count -eq 0) { return $null }
    foreach ($statement in $observed) {
        # (a rule told with "si" says what causes what: it goes before a rule about every one)
        $answer = Get-LambekWhyRule -Statement $statement -Language $language
        if (-not $answer) { $answer = Get-LambekWhyCategory -Statement $statement -Language $language }
        if ($answer) { return [pscustomobject]@{ Language = $language; Reply = $answer } }
    }
    return $null
}
