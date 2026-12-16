function Get-LambekJoinedName {
    # The names said together in a sentence: a word written with a capital joined by a word that joins (as the treebanks
    # tag it) to a word read as a name, whatever the tagger read it as ("Lola e Mimi", "Heidi und Lotte"); each written
    # as the conversation keeps names, without accents and in small letters. Nothing when there are none
    param([string] $Text, [string] $Language)

    $model = Get-LambekFormModel -Language $Language
    if (-not $model -or -not $Text) { return @() }
    $readings = @($model.ReadText($Text))
    Repair-LambekUnseenReading -Readings $readings -Model $model
    $found = [System.Collections.Generic.List[string]]::new()
    for ($r = 1; $r + 1 -lt $readings.Count; $r++) {
        if ("$($readings[$r].Upos)" -ne 'CCONJ') { continue }
        $left = $readings[$r - 1]
        $right = $readings[$r + 1]
        $capital = { param($reading) "$($reading.Form)" -cmatch '^\p{Lu}\p{Ll}' }
        if (-not (& $capital $left) -or -not (& $capital $right)) { continue }
        if ("$($left.Upos)" -ne 'PROPN' -and "$($right.Upos)" -ne 'PROPN') { continue }
        foreach ($reading in $left, $right) { $found.Add((ConvertTo-LambekNormalizedText -Text "$($reading.Form)")) }
    }
    return $found.ToArray()
}
