function Find-LambekOwnDefinition {
    # The meanings of a word written in its own language (for French: the Wiktionnaire), when that language has a file
    # of definitions (<language>.definitions.gz, read once). The word is taken with the accents the user wrote when the
    # dictionary has it so (two words that differ by an accent only are two words). A few senses only, the first one of
    # each entry before the others, as the dictionary orders them
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Word,

        [Parameter(Mandatory)]
        [string] $Language,

        # The word as the user wrote it, accents and all
        [string] $Written = $Word
    )

    if (-not $script:OwnDefinitions.ContainsKey($Language)) {
        $path = Join-Path $script:DictionaryPath "$Language.definitions.gz"
        $script:OwnDefinitions[$Language] = $(if (Test-Path -LiteralPath $path -PathType Leaf) { [LambekDefinitions]::Load($path) } else { $null })
    }
    $definitions = $script:OwnDefinitions[$Language]
    if (-not $definitions) { return $null }

    $found = @($definitions.Find($Word))
    if ($found.Count -eq 0) { return $null }
    # (the same letters with the same accents, when the user wrote them)
    $same = @($found | Where-Object { [string]::Equals($_.Word, $Written, [StringComparison]::OrdinalIgnoreCase) })
    if ($same.Count -gt 0) { $found = $same }

    # The first sense of each entry first, then the second ones..., four at most; said in the order of the dictionary
    $chosen = [System.Collections.Generic.List[object]]::new()
    for ($rank = 0; $rank -lt 3 -and $chosen.Count -lt 4; $rank++) {
        for ($at = 0; $at -lt $found.Count -and $chosen.Count -lt 4; $at++) {
            if ($rank -lt @($found[$at].Senses).Count) { $chosen.Add([pscustomobject]@{ Entry = $at; Rank = $rank }) }
        }
    }
    $senses = @($chosen | Sort-Object Entry, Rank | ForEach-Object {
            $entry = $found[$_.Entry]
            [pscustomobject]@{ Lemma = $entry.Word; Pos = $entry.Pos; Definition = $entry.Senses[$_.Rank]; Synonyms = @() }
        })
    return [pscustomobject]@{ Senses = $senses; Source = $definitions.Source }
}
