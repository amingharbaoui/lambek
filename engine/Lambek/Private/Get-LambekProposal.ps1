function Get-LambekProposal {
    <#
    .SYNOPSIS
        Asks the optional proposer which action a request Lambek did not understand looks like.
        It gives the best actions with their probabilities and one example sentence of the best one, or nothing
        when the proposer file is absent, when the request looks like no action, or when it is not sure enough.
        The example is only a "did you mean": it must go through the grammar and the checks like anything typed.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text,

        # The language of the example sentence; found from the text when not given
        [string] $Language,

        [ValidateRange(1, 20)]
        [int] $First = 3,

        # Under this probability nothing is proposed; -1 is the threshold fitted when the proposer was trained
        [double] $Threshold = -1,

        [string] $Path,

        [string] $AdapterPath
    )

    $model = Get-LambekProposerModel -Path $Path -AdapterPath $AdapterPath
    if (-not $model -or -not $Text.Trim()) { return }
    if ($Threshold -lt 0) { $Threshold = $model.Threshold }

    # The classes from the most probable; "none" first means the request asks for nothing Lambek does
    $probabilities = $model.Predict($Text)
    $order = [LambekTransformer]::Rank($probabilities)
    $best = $model.Classes[$order[0]]
    if ($best -eq 'none' -or $probabilities[$order[0]] -lt $Threshold) { return }

    $candidates = [System.Collections.Generic.List[object]]::new()
    foreach ($index in $order) {
        if ($model.Classes[$index] -eq 'none') { continue }
        if ($candidates.Count -ge $First) { break }
        $candidates.Add([pscustomobject]@{ Action = $model.Classes[$index]; Probability = [math]::Round($probabilities[$index], 4) })
    }

    if (-not $Language) { $Language = Get-LambekLanguage -Tokens @(Get-LambekLanguageToken -Text $Text) }
    $example = Get-LambekProposalExample -Action $best -Language $Language -Text $Text
    [pscustomobject]@{
        PSTypeName  = 'Lambek.Proposal'
        Action      = $best
        Probability = [math]::Round($probabilities[$order[0]], 4)
        Example     = $example.Text
        Language    = $example.Language
        Threshold   = [math]::Round($Threshold, 4)
        Candidates  = $candidates.ToArray()
    }
}
