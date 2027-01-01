function Get-LambekGuardQuestion {
    # The questions of a step that a value given to it does not answer: it was asked not to act, to leave something out,
    # with a doubt, or on a condition. "Les pdf" said after "ne supprime pas les fichiers" never makes them deleted. What
    # is left out is answered only by a value of an exception ("sauf les pdf")
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Step,

        # The parameter given a value now, when there is one
        [string] $Name,

        # The values of the step with that one
        [System.Collections.IDictionary] $Parameters = @{}
    )

    $asked = @($Step.Questions | Where-Object { $_ })
    if ($asked.Count -eq 0 -or -not $Step.Action) { return }
    # (nor is "did you mean ... or ...?" about something that would change files: a folder does not say which)
    if ($Step.Status -eq 'Ambiguous' -and $Step.Risk -ne 'low') { return $asked }
    $lexicon = Get-LambekLexicon -Language $Step.Language
    $kept = @($lexicon.NegationQuestion)
    if ($lexicon.Dialogue -and $lexicon.Dialogue['Say']) { $kept += $lexicon.Dialogue.Say['ConditionalOrder'] }
    $exception = $Name -and $Name -in @(Get-LambekExceptionParameter -ActionId $Step.Action -Language $Step.Language | ForEach-Object { $_.Name })
    if (-not $exception) { $kept += $lexicon.ExclusionQuestion }
    $doubt = '^' + [regex]::Escape($lexicon.DoubtQuestion).Replace('\{0}', '.+') + '$'
    # ("which file exactly?" is answered by a name, an order or a count: the folder given after "delete a file" does not
    # say which of its files, unless it holds one)
    $action = (Get-LambekAction -Id $Step.Action).Action
    if ($action.ContainsKey('Which') -and $Name -notin @($action.Which.By) -and (Get-LambekCandidateCount -Action $action -Values $Parameters) -ne 1) {
        $kept += @($action.Which.Question.Values)
    }
    $asked | Where-Object { $_ -in $kept -or $_ -match $doubt }
}
