function Find-LambekCategoryQuestion {
    [CmdletBinding()]
    param(
        # What was asked and cannot be concluded
        [Parameter(Mandatory)]
        [pscustomobject] $Ask,

        # What was told, each with its reading, and the same as clauses (see Category.cs)
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $Premises,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [LambekCategoryStatement[]] $Statements,

        [Parameter(Mandatory)]
        [hashtable] $Atoms,

        [Parameter(Mandatory)]
        [string] $Language
    )

    # The question that would settle what cannot be concluded: every question Lambek could ask about what it was told
    # ("Tom est-il un chat ?", "tous les mammiferes sont-ils des animaux ?") is tried both ways, its answer yes added to
    # what was told, then its answer no, and the question kept is the one after which the most answers are known: both
    # when one does, else one. A question whose answer already follows is never asked, nor the question itself.
    # Nothing when no question would help
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $forms = Get-LambekCategoryForm -Items (@($Premises | ForEach-Object { $_.Item }) + @($Ask)) -Language $Language
    $individual = ''
    if ($Ask.Individual) { $individual = $Ask.Individual.Key }
    $asked = ($Ask.Predicate.Atoms -join '+')
    $outcome = {
        param([LambekCategoryStatement] $extra)
        $with = [LambekCategoryStatement[]] (@($Statements) + @($extra))
        if ([LambekCategories]::Follows($with, (Get-LambekCategoryOpposite -Item $Ask -Atoms $Atoms -Individual $individual))) { return 'yes' }
        if ([LambekCategories]::Follows($with, (Get-LambekCategoryOpposite -Item $Ask -Atoms $Atoms -Individual $individual -No))) { return 'no' }
        return 'unknown'
    }
    $best = $null
    $bestScore = 0
    foreach ($candidate in @(Get-LambekCategoryCandidate -Ask $Ask -Forms $forms -Language $Language)) {
        # (the question itself, or a part of it, settles nothing new)
        if ((($candidate.Yes.Predicate.Atoms) -join '+') -eq $asked -and ($candidate.Kind -eq 'one' -or ($candidate.Yes.Subject.Atoms -join '+') -eq ($Ask.Subject.Atoms -join '+'))) { continue }
        $yes = ConvertTo-LambekCategoryStatement -Item $candidate.Yes -Atoms $Atoms
        $no = ConvertTo-LambekCategoryStatement -Item $candidate.No -Atoms $Atoms
        # (a question whose answer follows already, either way, is not asked)
        if (-not [LambekCategories]::Satisfiable([LambekCategoryStatement[]] (@($Statements) + @($yes)))) { continue }
        if (-not [LambekCategories]::Satisfiable([LambekCategoryStatement[]] (@($Statements) + @($no)))) { continue }
        # (nor a question about every one of a kind that a yes could only make true by there being none of them)
        if ($candidate.Kind -eq 'all') {
            $some = [pscustomobject]@{ Kind = 'some'; Subject = $candidate.Yes.Subject; Predicate = $candidate.Yes.Subject; Individual = $null }
            if (-not [LambekCategories]::Satisfiable([LambekCategoryStatement[]] (@($Statements) + @($yes) + @(ConvertTo-LambekCategoryStatement -Item $some -Atoms $Atoms)))) { continue }
        }
        $ifYes = & $outcome $yes
        $ifNo = & $outcome $no
        $score = @($ifYes, $ifNo | Where-Object { $_ -ne 'unknown' }).Count
        if ($score -gt $bestScore) {
            $best = [pscustomobject]@{ Candidate = $candidate; IfYes = $ifYes; IfNo = $ifNo }
            $bestScore = $score
            if ($score -eq 2) { break }
        }
    }
    if (-not $best) { return $null }

    # The question, and what each answer would give, said to the user; what each answer is, kept as it would be told
    $pairs = @{ askis = @('is', 'isnot'); askdoes = @('is', 'isnot'); askall = @('all', 'notall'); asksome = @('some', $null); asksomenot = @('somenot', 'notsomenot'); askno = @('no', $null) }
    $consequence = {
        param([string] $result)
        if ($result -eq 'unknown') { return $null }
        $shape = $pairs[$Ask.Kind][$(if ($result -eq 'yes') { 0 } else { 1 })]
        if (-not $shape) { return $data['NoneThereInline'] }
        return Get-LambekCategorySentence -Item $Ask -Shape $shape -Language $Language
    }
    $candidate = $best.Candidate
    $question = Get-LambekCategorySentence -Item $candidate.Yes -Shape $candidate.Shape -Language $Language -Shapes 'Asks'
    if (-not $question) { return $null }
    $plainQuestion = Get-LambekCategorySentence -Item $candidate.Yes -Shape $candidate.Shape -Language $Language -Shapes 'Asks' -Plain
    if ($plainQuestion -cmatch '^\p{Ll}') { $question = $question.Substring(0, 1).ToLowerInvariant() + $question.Substring(1) }
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add(($data['Decide'] -f $question))
    $said = & $consequence $best.IfYes
    if ($said) { $lines.Add(($data['IfYes'] -f $said)) }
    $said = & $consequence $best.IfNo
    if ($said) { $lines.Add(($data['IfNo'] -f $said)) }
    $yesShape = $(if ($candidate.Kind -eq 'one') { 'is' } else { 'all' })
    $noShape = $(if ($candidate.Kind -eq 'one') { 'isnot' } else { 'notall' })
    return [pscustomobject]@{
        Lines = $lines.ToArray()
        Yes   = Get-LambekCategorySentence -Item $candidate.Yes -Shape $yesShape -Language $Language -Plain
        No    = Get-LambekCategorySentence -Item $candidate.Yes -Shape $noShape -Language $Language -Plain
    }
}
