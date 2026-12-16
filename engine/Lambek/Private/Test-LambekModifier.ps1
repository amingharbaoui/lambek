function Test-LambekModifier {
    # True when a loaded pack says the word of what follows: a sort b b^l before a word of sort b ("scheduled task").
    # -Apposed: what follows is a name of sort b, and the word is the noun of that sort ("task Backup")
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)] [string] $Word,
        [Parameter(Mandatory)] [string] $Head,
        [switch] $Apposed
    )

    $word = ConvertTo-LambekNormalizedText -Text $Word
    $head = $(if ($Apposed) { $Head } else { ConvertTo-LambekNormalizedText -Text $Head })
    foreach ($pack in $script:Packs.Values) {
        $nouns = @(foreach ($words in $pack.Words.Values) { if ($words.ContainsKey($word)) { $words[$word] } })
        if ($nouns.Count -eq 0) { continue }
        $heads = @(foreach ($words in $pack.Words.Values) { if ($words.ContainsKey($head)) { $words[$head] } })
        foreach ($type in $nouns) {
            if ($Apposed) { if ($type -cmatch '^[a-z]$' -and $type -cin $heads) { return $true } }
            elseif ($type -cmatch '^(?<sort>[a-z]) \k<sort>\^l$' -and $Matches['sort'] -cin $heads) { return $true }
        }
    }
    return $false
}
