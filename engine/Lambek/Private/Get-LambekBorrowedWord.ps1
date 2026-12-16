function Get-LambekBorrowedWord {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]] $Tokens,

        [Parameter(Mandatory)]
        [string] $Language
    )

    # Code-switching: a word the frame language does not know, but another language does ("supprime les files"),
    # is read in that language; the other languages are tried from the one most present in the sentence
    $borrowed = [ordered]@{}
    $matrix = Get-LambekLexicon -Language $Language
    $scores = Get-LambekLanguageScore -Tokens $Tokens
    $others = @($scores.Keys | Where-Object { $_ -ne $Language } | Sort-Object @{ Expression = { $scores[$_] }; Descending = $true }, { $_ })
    foreach ($token in $Tokens) {
        if ($token -notmatch '^\p{L}{2,}$' -or $borrowed.Contains($token)) { continue }
        if ($matrix.StopWords.Contains($token) -or $matrix.Vocabulary.Contains($token) -or $matrix.BaseForms.ContainsKey($token) -or $matrix.TalkWords.Contains($token)) { continue }
        if ($token -in $matrix.Negations -or $token -in $matrix.Exclusions) { continue }
        foreach ($other in $others) {
            $lexicon = Get-LambekLexicon -Language $other
            if ($lexicon.Vocabulary.Contains($token) -or $lexicon.BaseForms.ContainsKey($token)) {
                $borrowed[$token] = $other
                break
            }
        }
    }
    return $borrowed
}
