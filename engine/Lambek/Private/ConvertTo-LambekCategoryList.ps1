function ConvertTo-LambekCategoryList {
    param([string] $Text, [string] $Language)

    # "Rex, Max et Tom sont des chiens" is "Rex et Max et Tom sont des chiens": the commas of a list of names ended by a
    # word that joins (General.And, learned) say that word. Each one listed is written with a capital; the one that
    # opens the sentence is one only when the forms model reads it a name there
    if ($Text -notmatch ',') { return $Text }
    $joins = @(Get-LambekConjunctionWord -Language $Language)
    if ($joins.Count -eq 0) { return $Text }
    $words = (@($joins) | ForEach-Object { [regex]::Escape("$_") }) -join '|'
    $list = [regex]::Match($Text, "(?<![\p{L}])(?<names>\p{Lu}[\p{L}-]*(?:\s*,\s*\p{Lu}[\p{L}-]*)+)\s+(?<join>$words)\s+\p{Lu}[\p{L}-]*(?![\p{L}])")
    if (-not $list.Success) { return $Text }
    if ($list.Index -eq 0) {
        $model = Get-LambekFormModel -Language $Language
        if (-not $model) { return $Text }
        # (read with its commas, as it was written: "Rex Rudi" without its comma reads as a noun before a name)
        $tags = @($model.ReadText($Text))
        if ($tags.Count -eq 0 -or "$($tags[0].Upos)" -ne 'PROPN') { return $Text }
    }
    $names = [regex]::Replace($list.Groups['names'].Value, '\s*,\s*', " $($list.Groups['join'].Value) ")
    return $Text.Substring(0, $list.Groups['names'].Index) + $names + $Text.Substring($list.Groups['names'].Index + $list.Groups['names'].Length)
}
