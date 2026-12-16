function Get-LambekUnresolved {
    param([pscustomobject] $Plan)

    # Words Lambek did not know in the turns before, carried until a plan runs (the last three)
    $unresolved = [System.Collections.Generic.List[object]]::new()
    if ($Plan.PSObject.Properties['Unresolved']) { foreach ($item in $Plan.Unresolved) { $unresolved.Add($item) } }
    if ($Plan.Status -ne 'Ready') {
        foreach ($step in $Plan.Steps) {
            if (-not $step.PSObject.Properties['Guess'] -or -not $step.Guess) { continue }
            $said = Get-LambekMemoryTerm -Text $step.Clause -Language $step.Guess.Language
            $unresolved.Add([pscustomobject]@{
                    Word     = $step.Guess.Word
                    Token    = $step.Guess.Token
                    Language = $step.Guess.Language
                    Types    = @($step.Guess.Types)
                    Terms    = @($said.Terms)
                })
        }
    }
    return @($unresolved | Select-Object -Last 3)
}
