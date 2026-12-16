function Get-LambekImagineSentence {
    param([pscustomobject] $Item, [string] $Shape, [string] $Language)

    # A sentence of the imagined world, in the conditional: "Tweety ne volerait pas", "vous seriez mortel"
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $said = $Item.PSObject.Copy()
    $said.Written = $Item.Written.PSObject.Copy()
    if ($Item.Verb) {
        $lemma = (($Item.Predicate.Atoms[0] -replace '^v:', '') -replace '>.*$', '')
        $person = $(if ($Item.Individual -and $Item.Individual.Key -eq 'speaker') { 'speaker' } else { 'one' })
        $tag = "$($data['Imagine']['VerbForms'][$person])"
        $form = $lemma
        if ($tag) {
            $dictionary = Get-LambekDictionary -Language $Language
            $found = @($dictionary.Forms($lemma, $Language, 'v', $tag))
            if ($found.Count -eq 0) { return $null }
            $form = "$($found[0])"
        }
        $said.Written.Predicate = $form
    }
    return Get-LambekCategorySentence -Item $said -Shape $Shape -Language $Language -Shapes 'Imagine'
}
