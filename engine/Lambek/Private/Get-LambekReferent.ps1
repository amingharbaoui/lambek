function Get-LambekReferent {
    [CmdletBinding()]
    param(
        # The pronoun said: "elle", "he"
        [Parameter(Mandatory)]
        [string] $Pronoun,

        [Parameter(Mandatory)]
        [string] $Language,

        # The verb of the sentence the pronoun is the subject of: "be", "habiter"
        [string] $Verb
    )

    # Who or what a pronoun stands for, among what was told in the conversation, as Lambek already does for files:
    # the salience of Lappin and Leass (1994) - recency 100, subject 80, direct object 50, head noun 80, not in an
    # adverbial 50 - halved for each thing told since; then agreement, from the dictionaries: gender and number,
    # and for "it" something that is not a person. Two candidates as salient as each other: nobody is chosen
    $general = (Get-LambekLexicon -Language $Language).Dialogue['General']
    if (-not $general -or -not $general['PronounFeatures'] -or -not $general['PronounFeatures'].Contains($Pronoun)) { return $null }
    $wanted = @("$($general['PronounFeatures'][$Pronoun])" -split ' ')
    $told = @((Get-LambekTold).ToArray() | Where-Object { $_.PSObject.Properties['Language'] -and $_.Language -eq $Language })
    # A place: what was only told after a word of place ("in Lyon", "a Paris"). A place is what "it" stands for,
    # or what "il"/"elle" stands for when the sentence says where it is ("elle est en France"); never someone who
    # lives or works ("he lives in Paris" after "my sister lives in Lyon" is not about Lyon)
    $logic = $general['Logic']
    $places = @{}
    foreach ($fact in $told) {
        $where = $fact.Parameters
        if ($fact.PSObject.Properties['Values']) { $where = $fact.Values }
        if (-not $where -or -not $logic) { continue }
        foreach ($name in @($where.Keys)) {
            if ($name -in @($logic['place'])) { $places[(ConvertTo-LambekNormalizedText -Text "$($where[$name])")] = $true }
        }
    }
    $plain = if ($Verb) { ConvertTo-LambekNormalizedText -Text $Verb } else { '' }
    $copula = $plain -and ("verb:$plain" -in @($logic['copula']) -or $plain -in @($logic['copula']))
    $placeAgrees = $wanted.Count -gt 2 -and $wanted[2] -eq 'thing'
    if ($wanted.Count -le 2 -and $copula) { $placeAgrees = $true }
    $scores = [ordered]@{}
    for ($i = 0; $i -lt $told.Count; $i++) {
        $fact = $told[$i]
        $age = $told.Count - 1 - $i
        $phrases = [System.Collections.Generic.List[object]]::new()
        if ($fact.Agent -ne 'speaker' -and $fact.Name) { $phrases.Add(@($fact.Name, (100 + 80 + 80 + 50))) }
        $roles = $fact.Parameters
        if ($fact.PSObject.Properties['Values']) { $roles = $fact.Values }
        if ($roles) {
            foreach ($name in @($roles.Keys)) {
                if ("$($fact.Action)".StartsWith('verb:') -eq $false) { continue }
                $weight = 100 + 80
                if ($name -eq 'object') { $weight += 50 + 50 }
                $phrases.Add(@("$($roles[$name])", $weight))
            }
        }
        foreach ($phrase in $phrases) {
            $text = "$($phrase[0])"
            if (-not $text -or -not (Test-LambekAgreement -Phrase $text -Wanted $wanted -Language $Language)) { continue }
            $key = ConvertTo-LambekNormalizedText -Text $text
            # ("il pleut": the "il" that stands for nobody is no one a pronoun can stand for)
            if ($key -in @($general['Pronouns'])) { continue }
            if ($places.ContainsKey($key) -and -not $placeAgrees) { continue }
            $score = [double] $phrase[1] / [math]::Pow(2, $age)
            if (-not $scores.Contains($key)) { $scores[$key] = [pscustomobject]@{ Text = $text; Score = 0.0 } }
            $scores[$key].Score += $score
        }
    }
    $ranked = @($scores.Values | Sort-Object -Property Score -Descending)
    if ($ranked.Count -eq 0) { return $null }
    if ($ranked.Count -gt 1 -and $ranked[1].Score -eq $ranked[0].Score) { return $null }
    return $ranked[0].Text
}
