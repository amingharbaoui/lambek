function Get-LambekConfirmLabel {
    # What a yes would do, said on the link that gives it: the verb of the action and what it counts ("Supprimer 3
    # fichiers", "Move 2 files"), and the verb alone for the button of a code. Nothing when more than one step would
    # change something, or when the action has no verb in this language: the app then says it in its own words
    param([pscustomobject] $Plan, [pscustomobject] $Simulation, [string] $Language)

    $changing = @($Simulation.Steps | Where-Object { $_.Count -gt 0 -and $_.Risk -ne 'low' })
    if ($changing.Count -ne 1) { return $null }
    # (files are counted; a service or a process is named, when there are few: "Redemarrer nginx")
    $named = @($changing[0].Affected | Where-Object { $_ })
    if (-not $changing[0].Summary -and ($named.Count -eq 0 -or $named.Count -gt 3)) { return $null }
    $step = $Plan.Steps[$changing[0].Step - 1]
    if (-not $step.Action) { return $null }
    # (in the language of the window when it is given, else in the language the step was asked in)
    if (-not $Language) { $Language = $step.Language }
    if (-not $Language) { return $null }
    try { $report = (Get-LambekLexicon -Language $Language).Answer.Report }
    catch { return $null }
    if (-not $report) { return $null }
    $verb = Get-LambekStepVerb -Step $step -Language $Language
    if (-not $verb) { return $null }
    $culture = [cultureinfo]::GetCultureInfo($Language)
    $verb = $verb.Substring(0, 1).ToUpper($culture) + $verb.Substring(1)
    if (-not $changing[0].Summary) {
        # (on servers, what a step affects is said "WIN01: nginx": the name is enough here, the rows say where)
        $names = @($named | ForEach-Object { ($_ -replace '^[A-Za-z0-9-]+: ', '') } | Select-Object -Unique)
        return [pscustomobject]@{ Label = "$verb $($names -join ', ')"; Verb = $verb }
    }
    return [pscustomobject]@{ Label = "$verb $(Format-LambekItemCount -Summary $changing[0].Summary -Report $report -Language $Language)"; Verb = $verb }
}
