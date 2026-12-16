function Set-LambekLastProof {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Keeps a value in memory only.')]
    # (Read: what was read, not told, with where it was read and the day: a fact of Wikidata. Conclusion: what the answer
    # says, in the shape of the facts it rests on ("category(is|name:socrate|mortel)"), for a checker that works it out
    # again from them alone. Forms: the facts as the reasoning read them, when it read them in another shape than the
    # one they are held in: "Marie est une etudiante" held as a thing told, read as "category(is|name:marie|etudiant)")
    # Assumed: what the answer supposes without it being told ("et si Tom etait un chat ?"), in the same shape as Forms
    # Consulted: what a source that is no one said for it, as the answer said it ("D'apres le dictionnaire, ..."), so
    # that a "pourquoi ?" says it again, apart from what was told
    # AssumedFrom: where each thing assumed comes from, in the same order (the dictionary named, or the words themselves)
    # Least: whether no fewer sentences could give the answer, and below how many that was checked (LambekCategoryProof)
    # Verdict: what the answer was, in the four values (Get-LambekVerdict), when the part that answered says it: "both"
    # rests on what contradicts itself, each side checked
    param([object[]] $Facts = @(), [string] $Calculation = '', [string[]] $Said = @(), [object[]] $Read = @(), [string[]] $Conclusion = @(), [string[]] $Forms = @(), [string[]] $Assumed = @(), [string[]] $Consulted = @(), [object[]] $AssumedFrom = @(), [object] $Least = $null, [string] $Verdict = '')

    if ($null -eq $script:LastProofs) { $script:LastProofs = [System.Collections.Generic.Dictionary[object, object]]::new([System.Collections.Generic.ReferenceEqualityComparer]::Instance) }
    $here = Get-LambekTold
    if (@($Facts).Count -eq 0 -and @($Said).Count -eq 0 -and @($Read).Count -eq 0) { [void] $script:LastProofs.Remove($here); return }
    $assumedNow = @($Assumed | Where-Object { $_ })
    $script:LastProofs[$here] = [pscustomobject]@{ Facts = @($Facts); Calculation = $Calculation; Said = @($Said); Read = @($Read); Conclusion = @($Conclusion); Forms = @($Forms); Assumed = $assumedNow; Consulted = @($Consulted | Where-Object { $_ }); Sources = @(Get-LambekProofSource -Facts $Facts -Said $Said -Read $Read -Assumed $assumedNow -AssumedFrom $AssumedFrom -Calculation $Calculation)
        Least = $(if ($Least) { [pscustomobject]@{ Least = [bool] $Least.Least; Checked = [int] $Least.Checked } } else { $null }); Verdict = $Verdict
    }
}
