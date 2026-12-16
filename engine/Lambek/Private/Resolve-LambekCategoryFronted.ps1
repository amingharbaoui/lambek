function Resolve-LambekCategoryFronted {
    param([string] $Text, [string] $Language)

    # A sentence that had words before it ("eigentlich ist Rex eine Katze", "eigenlijk is Max groter dan Tom"): read as it
    # is; else, when it starts with a verb, with the verb put after the one it is about, one to three words on, as a
    # sentence alone says it ("Rex ist eine Katze"), when it then reads as a thing told or one compared with another
    $told = 'is', 'isnot', 'does', 'doesnot', 'all', 'no', 'some', 'somenot'
    $reads = {
        param([string] $said)
        $read = Read-LambekCategorySentence -Sentence $said -Language $Language
        if ($read -and $read.Kind -in $told) { return $true }
        return @(Read-LambekComparison -Sentence $said -Language $Language | Where-Object { $_ }).Count -gt 0
    }
    if (& $reads $Text) { return $Text }
    $words = @($Text -split '\s+' | Where-Object { $_ })
    $model = Get-LambekFormModel -Language $Language
    if (-not $model -or $words.Count -lt 3) { return $Text }
    $first = @($model.Read([string[]] $words))[0]
    if ("$($first.Upos)" -notin 'VERB', 'AUX') { return $Text }
    for ($k = 1; $k -le 3 -and $k -lt $words.Count - 1; $k++) {
        $moved = (@($words[1..$k]) + @($words[0]) + @($words[($k + 1)..($words.Count - 1)])) -join ' '
        if (& $reads $moved) { return $moved }
    }
    return $Text
}
