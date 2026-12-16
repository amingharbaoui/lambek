function Format-LambekComparisonContrary {
    param([pscustomobject] $Contrary, [string] $Language)

    # What the dictionaries say, said plainly: a language that has learned no sentence for it names the two words alone
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $named = $Contrary.From.Name
    if ($data.Contains('Contrary') -and "$($data['Contrary'])") { return ($data['Contrary'] -f $Contrary.Other, $Contrary.Of, $named) }
    return "$($Contrary.Other) <> $($Contrary.Of) ($named)"
}
