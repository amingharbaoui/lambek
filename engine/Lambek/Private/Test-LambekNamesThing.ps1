function Test-LambekNamesThing {
    # Whether a message names a thing the packs act on: a word whose type is what a verb of an order takes ("s o^l":
    # a word of type o, "directorios", "files"), and that is no small word of the language ("todo", "tout")
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text,

        [Parameter(Mandatory)]
        [string] $Language
    )

    $tokens = @([regex]::Matches((ConvertTo-LambekNormalizedText -Text $Text), '\p{L}+') | ForEach-Object Value)
    if ($tokens.Count -eq 0) { return $false }
    $grammar = Get-LambekGrammarLexicon -Language $Language
    $small = Get-LambekLearnedSmallWord -Language $Language
    # (the things the verbs of an order take, in this language)
    $things = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($types in $grammar.Words.Values) { foreach ($type in @($types)) { if ("$type" -match '^s (\w)\^l$') { [void] $things.Add($Matches[1]) } } }
    $words = @(@(ConvertTo-LambekBaseForm -Tokens $tokens -Language $Language) + $tokens | Select-Object -Unique)
    foreach ($word in $words) {
        if ($small.Contains($word) -or -not $grammar.Words.ContainsKey($word)) { continue }
        if (@(@($grammar.Words[$word]) | Where-Object { $things.Contains("$_") }).Count -gt 0) { return $true }
    }
    return $false
}
