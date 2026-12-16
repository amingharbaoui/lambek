function Read-LambekHolding {
    param([string] $Sentence, [string] $Language, [switch] $Listener)

    # "Marie a 2 ans", "j'ai 3 chats", "my sister has 5 cats", read with the grammar: who, how many, of what
    $problems = (Get-LambekLexicon -Language $Language).Dialogue['Problems']
    try { $request = ConvertTo-LambekRequest -Text $Sentence -Language $Language } catch { return $null }
    $reading = Get-LambekGeneralReading -Request $request -Listener:$Listener
    # In a problem, a name that is also a word ("Marie" is a form of "marier") is read as the name it is written as:
    # the sentence is read again with a name no dictionary knows in its place
    $first = [regex]::Match($Sentence, '^(?<name>\p{Lu}[\p{Ll}-]+)(?=\s)')
    if (-not $reading -and $first.Success) {
        $stand = 'Qzxw'
        try { $request = ConvertTo-LambekRequest -Text ($stand + $Sentence.Substring($first.Length)) -Language $Language } catch { return $null }
        $reading = Get-LambekGeneralReading -Request $request -Listener:$Listener
        if ($reading -and "$($reading.Name)" -eq $stand) { $reading.Name = $first.Groups['name'].Value }
        elseif ($reading) { $reading = $null }
    }
    if (-not $reading -or $reading.Kind -ne 'statement' -or ($reading.PSObject.Properties['Negated'] -and $reading.Negated)) { return $null }
    if ((ConvertTo-LambekNormalizedText -Text "$($reading.Verb)") -ne (ConvertTo-LambekNormalizedText -Text "$($problems['Have'])")) { return $null }
    if (@($reading.Roles.Keys).Count -ne 1 -or -not $reading.Roles.Contains('object')) { return $null }
    $object = "$($reading.Roles['object'])"
    # ("2 ans", "3 years" are read as a duration, one word for the grammar: the words as written say how many of what)
    if ($object -match '^_[a-z]+_$') { $object = [regex]::Match($Sentence, '\S+\s+\p{L}[\p{L}-]*\s*$').Value.Trim() }
    $match = [regex]::Match($object, '^(?<n>\S+)\s+(?<noun>\p{L}[\p{L}-]*)$')
    if (-not $match.Success) { return $null }
    $number = Get-LambekProblemNumber -Word $match.Groups['n'].Value -Language $Language
    if ($null -eq $number) { return $null }
    if ($reading.Agent -eq 'speaker') { $holder = Get-LambekProblemHolder -Written '' -Language $Language -Speaker }
    else { $holder = Get-LambekProblemHolder -Written "$($reading.Name)" -Language $Language -Listener:$Listener }
    if (-not $holder -or $holder.Key -eq 'all') { return $null }
    return [pscustomobject]@{ Holder = $holder; Number = $number; Noun = $match.Groups['noun'].Value; NounKey = (Get-LambekProblemNoun -Noun $match.Groups['noun'].Value -Language $Language) }
}
