function Get-LambekCategoryForm {
    param([object[]] $Items, [string] $Language)

    # Every kind of thing and everything said of them in the sentences told and asked, with the words the user wrote
    # for it: in the plural as a kind ("chats"), after "sont" ("des mammiferes"), after "est" ("un chat"), as a verb
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $forms = [ordered]@{}
    $entry = {
        param($term)
        $key = ($term.Atoms -join '+')
        if (-not $forms.Contains($key)) {
            $forms[$key] = [pscustomobject]@{ Atoms = @($term.Atoms); Verb = $false; SubjectPlural = ''; Quantifier = ''; SubjectSingular = ''; PredicatePlural = ''; PredicateSingular = ''; VerbPlural = ''; VerbSingular = ''; Object = '' }
        }
        $forms[$key]
    }
    foreach ($item in $Items) {
        if (-not $item) { continue }
        $plural = $item.Quantifier -in @($data['Plural']) -or (-not $item.Quantifier -and $item.Kind -in 'some', 'asksome')
        if ($item.Subject) {
            $form = & $entry $item.Subject
            if ($plural -and -not $form.SubjectPlural) { $form.SubjectPlural = $item.Written.Subject; $form.Quantifier = $item.Quantifier }
            elseif (-not $plural -and -not $form.SubjectSingular) { $form.SubjectSingular = $item.Written.Subject }
        }
        $form = & $entry $item.Predicate
        if ($item.Verb) {
            $form.Verb = $true
            if ($item.Written.Object) { $form.Object = $item.Written.Object }
            $speaker = $item.Individual -and $item.Individual.Key -eq 'speaker'
            if ($plural -and -not $form.VerbPlural) { $form.VerbPlural = $item.Written.Predicate }
            elseif (-not $plural -and -not $speaker -and -not $form.VerbSingular -and $item.Kind -notin 'askdoes') { $form.VerbSingular = $item.Written.Predicate }
        }
        elseif ($item.Member) { if (-not $form.SubjectPlural) { $form.SubjectPlural = $item.Written.Predicate } }
        elseif ($plural) { if (-not $form.PredicatePlural) { $form.PredicatePlural = $item.Written.Predicate } }
        elseif (-not $form.PredicateSingular) { $form.PredicateSingular = $item.Written.Predicate }
    }
    # What was not written is made from what was, when the dictionary can: "des mammiferes" is said of the kind
    # "mammiferes", and "un mammifere" of one; "chats" gives "des chats" and "un chat"; "volent" gives "vole"
    foreach ($form in $forms.Values) {
        if ($form.Verb) {
            $lemma = ($form.Atoms[0] -replace '^v:', '') -replace '>.*$', ''
            if (-not $form.VerbSingular) { $form.VerbSingular = Get-LambekCategoryVerbForm -Lemma $lemma -Language $Language -Person 'one' }
            if (-not $form.VerbPlural) { $form.VerbPlural = Get-LambekCategoryVerbForm -Lemma $lemma -Language $Language -Person 'many' }
            continue
        }
        $articles = @($data['PluralArticles'])
        if (-not $form.SubjectPlural -and $form.PredicatePlural -and $articles.Count -gt 0) {
            $tokens = @($form.PredicatePlural -split "[\s'\u2019]+" | Where-Object { $_ })
            if ($tokens.Count -gt 1 -and (ConvertTo-LambekNormalizedText -Text $tokens[0]) -in $articles) { $form.SubjectPlural = ($form.PredicatePlural -replace "^\S+?(?:\s+|['\u2019])", '') }
        }
        # (where nothing comes before a noun after "are", the dictionary says whether it names a kind: "mammals", not "black")
        if (-not $form.SubjectPlural -and $form.PredicatePlural -and $articles.Count -eq 0) {
            $one = ConvertTo-LambekCategorySingular -Text $form.PredicatePlural -Language $Language
            if ($one -and @($data['Indefinite'].Values | Where-Object { $one.StartsWith("$_ ") }).Count -gt 0) { $form.SubjectPlural = $form.PredicatePlural }
        }
        if (-not $form.PredicatePlural -and $form.SubjectPlural) {
            $form.PredicatePlural = $form.SubjectPlural
            if ($articles.Count -gt 0) { $form.PredicatePlural = "$($articles[0]) $($form.SubjectPlural)" }
        }
        if (-not $form.PredicateSingular) {
            # (said as a kind it is a noun; said after "sont" it is one only after an article, or when no adjective is spelled so)
            $sources = @(@($form.SubjectSingular, $true), @($form.SubjectPlural, $true), @($form.PredicatePlural, $null))
            foreach ($source in $sources) {
                if (-not $source[0]) { continue }
                $one = ConvertTo-LambekCategorySingular -Text $source[0] -Language $Language -Noun $source[1]
                if ($one) { $form.PredicateSingular = $one; break }
            }
        }
    }
    return $forms
}
