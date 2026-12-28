function Test-LambekPurpose {
    # Whether the verb an action was read from only says what for, after another order that no action does ("Cambia el
    # aviso para mostrar la fecha": the order is to change the notice, not to show the log): the sentence opens with a
    # verb of no action, its thing follows, then a small word and the infinitive of the action
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Step,

        [Parameter(Mandatory)]
        [pscustomobject] $Request
    )

    $found = Get-LambekAction -Id "$($Step.Action)"
    $tokens = @($Request.Tokens)
    $words = @($Request.Words)
    if (-not $found -or $tokens.Count -lt 4 -or $words.Count -ne $tokens.Count) { return $false }
    if ((Test-LambekActionVerb -Word $words[0]) -or (Test-LambekActionVerb -Word $tokens[0])) { return $false }
    $at = @(1..($words.Count - 1) | Where-Object { $words[$_] -in @($found.Action.Verbs) })
    if ($at.Count -eq 0 -or $at[0] -lt 3) { return $false }
    $model = Get-LambekFormModel -Language $Step.Language
    if (-not $model) { return $false }
    $read = @($model.Read([string[]] $tokens))
    if ($read.Count -ne $tokens.Count -or $read[0].Upos -ne 'VERB' -or "|$($read[0].Feats)|" -notlike '*|VerbForm=Fin|*') { return $false }
    if ("|$($read[$at[0]].Feats)|" -notlike '*|VerbForm=Inf|*' -or $read[$at[0] - 1].Upos -notin 'ADP', 'PART', 'SCONJ') { return $false }
    return @($read[1..($at[0] - 2)] | Where-Object { $_.Upos -eq 'NOUN' }).Count -gt 0
}
