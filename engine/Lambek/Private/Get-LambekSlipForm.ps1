function Get-LambekSlipForm {
    # The forms a word typed with one slip may have been meant as, each with how likely it is to be said to Lambek
    # (log10): the words Lambek is spoken with (its small words, the words of its packs, of talk) and the frequent
    # words of the language first, then the other forms of the dictionary, a hundred times less likely
    param([string] $Word, [string] $Language, [object] $Lexicon, [object] $Dictionary)

    $forms = [ordered]@{}
    $model = Get-LambekFluency -Language $Language
    $frequent = @()
    if ($model) { $frequent = @($model.Symbols | Where-Object { $_ -match '^\p{L}+$' }) }
    foreach ($known in @($Lexicon.StopWords) + @($Lexicon.Vocabulary) + @($Lexicon.TalkWords) + $frequent) {
        if ($known -match '^\p{L}+$' -and -not $forms.Contains($known) -and [LambekDictionary]::Slip($known, $Word)) { $forms[$known] = 0.0 }
    }
    # (the forms of the dictionary most written in the texts Lambek read, when there are many: "pient" is one slip from
    # "peint" among a dozen; too many and the slip says nothing)
    $near = @($Dictionary.Near($Word, $Language, 64))
    if ($near.Count -gt 64) { $near = @() }
    $counted = Get-LambekWordCount -Language $Language
    if ($near.Count -gt 8) {
        if ($counted) { $near = @($near | Sort-Object @{ Expression = { $counted.Counts.Of($_) }; Descending = $true }, @{ Expression = { $_ }; Descending = $false } -Stable | Select-Object -First 8) }
        else { $near = @() }
    }
    foreach ($form in $near) {
        $plain = ConvertTo-LambekNormalizedText -Text $form
        if (-not $forms.Contains($form) -and -not $forms.Contains($plain)) { $forms[$form] = -2.0 }
    }
    foreach ($form in $forms.Keys) { [pscustomobject]@{ Form = $form; Prior = $forms[$form] } }
}
