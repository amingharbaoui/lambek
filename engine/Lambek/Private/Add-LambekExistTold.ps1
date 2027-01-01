function Add-LambekExistTold {
    param([pscustomobject] $Told, [pscustomobject] $Sentence, [string] $Language)

    # Kept as told, and said back; the last number told of the same thing taken back, and said
    $say = (Get-LambekLexicon -Language $Language).Dialogue.Say
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $text = "$($Sentence.Original)".Trim().TrimEnd('.', '!', ';').Trim()
    $form = "exist($($Told.Number)|$(ConvertTo-LambekNormalizedText -Text $Told.Thing))"
    $fact = [pscustomobject]@{
        Action     = 'verb:exist'
        Parameters = [ordered]@{ number = "$($Told.Number)"; thing = $Told.Thing }
        What       = $text
        Agent      = 'world'
        Name       = ''
        Wish       = $false
        Time       = $null
        Day        = $null
        Told       = $null
        Text       = $text
        Said       = $null
        Language   = $Language
        Hash       = $null
        Negated    = $false
        Core       = "$form|"
        Form       = $form
        Joined     = $null
    }
    $lines = [System.Collections.Generic.List[string]]::new()
    $last = @(Get-LambekExistTold -Thing $Told.Thing -Language $Language)
    $shape = 'Noted'
    if (-not (Test-LambekKept -What 'Told')) { $shape += 'Here' }
    $lines.Add(($say[$shape] -f (Format-LambekFact -Fact $fact -Language $Language -Register 'vous')))
    $taken = @($last | Where-Object { "$(Get-LambekExistValue -Fact $_ -Name 'number')" -ne "$($Told.Number)" })
    foreach ($old in $taken) { Set-LambekToldReplaced -Fact $old -By $fact }
    if ($taken.Count -gt 0) {
        if ($data['Replaced']) { $lines.Add($data['Replaced']) }
        foreach ($old in $taken) { $lines.Add("- $(Format-LambekFact -Fact $old -Language $Language -Register 'vous' -Bare)") }
    }
    # (the same number told again is not told twice)
    $facts = @(if (@($last | Where-Object { "$(Get-LambekExistValue -Fact $_ -Name 'number')" -eq "$($Told.Number)" }).Count -eq 0) { $fact })
    Set-LambekLastProof
    return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
}
