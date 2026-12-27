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
        [string] $Name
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
    $asked | Where-Object { $_ -in $kept -or $_ -match $doubt }
}
