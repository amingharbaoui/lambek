function Get-LambekCategoryVerbForm {
    param([string] $Lemma, [string] $Language, [string] $Person)

    # The form of a verb for one, for the user, or for many ("vole", "vole", "volent"); the verb itself where the
    # language says the form is its base ("does it fly")
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $tag = "$($data['VerbForms'][$Person])"
    if (-not $tag) { return $Lemma }
    $dictionary = Get-LambekDictionary -Language $Language
    if (-not $dictionary) { return '' }
    $found = @($dictionary.Forms($Lemma, $Language, 'v', $tag))
    if ($found.Count -gt 0) { return "$($found[0])" }
    return ''
}
