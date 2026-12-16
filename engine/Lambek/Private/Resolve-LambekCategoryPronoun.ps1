function Resolve-LambekCategoryPronoun {
    param([string] $Text, [string] $Language, [string] $Verb)

    # Who a pronoun of the third person stands for in a question ("aime-t-il le lait", "does he like milk"): the one
    # told of last whose gender and number agree with it, as the forms model reads them, the pronoun's own and those
    # of the words said of each one ("Marie est une etudiante" is feminine); a word read without them agrees with
    # any. Two told of in the same sentence, both agreeing: nobody, as nobody when nothing agrees. Only what was told
    # before, here or earlier in the message ("Tom est un chat. Il est noir."), never what is asked
    if ($script:CategoryResolving) { return $null }
    $model = Get-LambekFormModel -Language $Language
    if (-not $model) { return $null }
    $words = @($Text.Trim() -split '\s+' | Where-Object { $_ })
    if ($words.Count -ne 1) { return $null }
    $pronoun = @($model.Read([string[]] @($words[0])))
    if ($pronoun.Count -ne 1 -or "$($pronoun[0].Upos)" -ne 'PRON') { return $null }
    $feats = "|$($pronoun[0].Feats)|"
    if ($feats -notmatch '\|Person=3\|' -or $feats -notmatch '\|PronType=Prs\|') { return $null }
    $feature = { param($text, $name) if ($text -match "\|$name=(\w+)\|") { $Matches[1] } else { '' } }
    $gender = & $feature $feats 'Gender'
    $number = & $feature $feats 'Number'
    # (one read without a number is as many as the verb said with it: "blaffen zij" is "they", "blaft zij" "she")
    if (-not $number -and $Verb) {
        $with = @($model.Read([string[]] @(@($Verb.Trim() -split '\s+')[0], $words[0])))
        if ($with.Count -eq 2 -and "|$($with[0].Feats)|" -match '\|Number=Plur\|') { $number = 'Plur' }
    }
    # (one told of is never "ils" or "they": several are, which the rules read here do not keep together)
    if ($number -eq 'Plur') { return $null }
    $script:CategoryResolving = $true
    try { $known = @(Get-LambekCategoryKnown -Language $Language) + @($(if ($null -ne $script:CategoryMessage) { $script:CategoryMessage })) }
    finally { $script:CategoryResolving = $false }
    return (Find-LambekCategoryReferent -Known $known -Gender $gender -Number $number -Language $Language)
}
