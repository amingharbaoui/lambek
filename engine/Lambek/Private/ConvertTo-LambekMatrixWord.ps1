function ConvertTo-LambekMatrixWord {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Word,

        # The language the word comes from, and the language of the sentence
        [Parameter(Mandatory)]
        [string] $From,

        [Parameter(Mandatory)]
        [string] $To
    )

    # Through English, the pivot of the glosses of the packs: "files" in a French sentence is "fichier".
    # A word with no gloss stays as it is
    $english = $Word
    if ($From -ne 'en') {
        $english = $null
        foreach ($pack in $script:Packs.Values) {
            if ($pack.Gloss.ContainsKey($From) -and $pack.Gloss[$From].ContainsKey($Word)) { $english = $pack.Gloss[$From][$Word]; break }
        }
        if (-not $english) { return $Word }
    }
    if ($To -eq 'en') { return $english }
    # Back from English: the words of the sentence's language glossed that way, the one the pack types first (sorted)
    $found = foreach ($pack in $script:Packs.Values) {
        if (-not $pack.Gloss.ContainsKey($To)) { continue }
        foreach ($entry in $pack.Gloss[$To].GetEnumerator()) {
            if ($entry.Value -eq $english) { [pscustomobject]@{ Word = $entry.Key; Typed = $pack.Words.ContainsKey($To) -and $pack.Words[$To].ContainsKey($entry.Key) } }
        }
    }
    $best = @($found | Sort-Object @{ Expression = 'Typed'; Descending = $true }, Word | Select-Object -First 1)
    if ($best.Count -eq 0) { return $Word }
    return $best[0].Word
}
