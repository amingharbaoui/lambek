function Get-LambekCategoryCandidate {
    param([pscustomobject] $Ask, [System.Collections.IDictionary] $Forms, [string] $Language)

    # The questions Lambek could ask, each as what its answer yes and its answer no would tell:
    # about the one asked about ("est-ce que Tom est un chat ?"), or about every one of a kind
    # ("est-ce que tous les mammiferes sont des animaux ?")
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    if ($Ask.Kind -in 'askis', 'askdoes') {
        $who = $Ask.Individual
        foreach ($form in $Forms.Values) {
            if (@($form.Atoms | Where-Object { -not "$_".StartsWith('of:') }).Count -eq 0) { continue }
            $written = [pscustomobject]@{ Subject = $who.Written; Predicate = ''; Object = '' }
            $member = $false
            if ($form.Verb) {
                $verb = $form.VerbSingular
                if ($who.Key -eq 'speaker') { $verb = Get-LambekCategoryVerbForm -Lemma (($form.Atoms[0] -replace '^v:', '') -replace '>.*$', '') -Language $Language -Person 'speaker' }
                if (-not $verb) { continue }
                $written.Predicate = $verb
                $written.Object = $form.Object
            }
            elseif ($form.PredicateSingular) { $written.Predicate = $form.PredicateSingular }
            elseif ($form.SubjectPlural) { $written.Predicate = $form.SubjectPlural; $member = $true }
            else { continue }
            $make = { param($kind) [pscustomobject]@{ Kind = $kind; Quantifier = ''; Subject = $null; Individual = $who; Predicate = [pscustomobject]@{ Atoms = @($form.Atoms) }; Verb = $form.Verb; Member = $member; Written = $written } }
            [pscustomobject]@{ Kind = 'one'; Shape = 'is'; Yes = (& $make 'is'); No = (& $make 'isnot') }
        }
        return
    }
    if ($Ask.Kind -notin 'askall', 'asksome', 'asksomenot', 'askno') { return }
    foreach ($kind in $Forms.Values) {
        if ($kind.Verb -or -not $kind.SubjectPlural) { continue }
        $quantifier = $(if ($kind.Quantifier -and $data['AllOf'].Contains($kind.Quantifier)) { "$($data['AllOf'][$kind.Quantifier])" } else { '' })
        if (-not $quantifier) {
            $one = ConvertTo-LambekCategorySingular -Text $kind.SubjectPlural -Language $Language
            $gender = $(if ($one -and $data['Indefinite']['f'] -ne $data['Indefinite']['m'] -and $one.StartsWith("$($data['Indefinite']['f']) ")) { 'f' } else { 'm' })
            $quantifier = "$($data['AllByGender'][$gender])"
        }
        foreach ($said in $Forms.Values) {
            if ($said -eq $kind) { continue }
            if (@($said.Atoms | Where-Object { -not "$_".StartsWith('of:') }).Count -eq 0) { continue }
            $predicate = $(if ($said.Verb) { $said.VerbPlural } else { $said.PredicatePlural })
            if (-not $predicate) { continue }
            $written = [pscustomobject]@{ Subject = $kind.SubjectPlural; Predicate = $predicate; Object = $(if ($said.Verb) { $said.Object } else { '' }) }
            $make = { param($k) [pscustomobject]@{ Kind = $k; Quantifier = $quantifier; Subject = [pscustomobject]@{ Atoms = @($kind.Atoms) }; Individual = $null; Predicate = [pscustomobject]@{ Atoms = @($said.Atoms) }; Verb = $said.Verb; Member = $false; Written = $written } }
            [pscustomobject]@{ Kind = 'all'; Shape = 'all'; Yes = (& $make 'all'); No = (& $make 'somenot') }
        }
    }
}
