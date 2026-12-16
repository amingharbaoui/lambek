function Get-LambekProblemShown {
    param([pscustomobject] $Holder, [string] $Language)

    # The name of one who has, in an equation: "vous", "Marie", "votre soeur"
    $say = (Get-LambekLexicon -Language $Language).Dialogue.Say
    if ($Holder.Key -eq 'speaker') { return $say['Speaker'] }
    $general = (Get-LambekLexicon -Language $Language).Dialogue['General']
    $side = $general['OtherSide']
    $words = foreach ($word in ($Holder.Written -split '\s+')) {
        $plain = ConvertTo-LambekNormalizedText -Text $word
        if ($side -and $side['Words'] -and $side['Words'].Contains($plain)) { $side['Words'][$plain] } else { $word }
    }
    $shown = ($words -join ' ')
    # ("Un pere" at the start of the sentence is "un pere" inside an equation; a name keeps its capital)
    if (@($words).Count -gt 1 -and (ConvertTo-LambekNormalizedText -Text @($words)[0]) -in @($general['Determiners'])) { $shown = $shown.Substring(0, 1).ToLowerInvariant() + $shown.Substring(1) }
    return $shown
}
