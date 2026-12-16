function Format-LambekCategoryCircle {
    param([pscustomobject] $Circle, [string] $Language)

    # What the dictionary says, said plainly, with the words as the dictionary writes them: a language that has learned
    # no sentence for it names the two words alone
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $named = Get-LambekDictionarySource -Language $Language
    if ($data.Contains('Circle') -and "$($data['Circle'])") { return ($data['Circle'] -f $Circle.Under, $Circle.Above, $named) }
    return "$($Circle.Under) -> $($Circle.Above) ($named)"
}
