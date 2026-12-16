function Add-LambekTold {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan
    )

    # The meanings read in the plan are kept, once each, and the oldest go when there are too many.
    # Each one is also written in the journal, with the day and the words it was told in
    $told = Get-LambekTold
    foreach ($step in @($Plan.Steps)) {
        if ($step.PSObject.Properties['Asked'] -and $step.Asked -and $step.Asked.PSObject.Properties['Forget'] -and $step.Asked.Forget) { Clear-LambekTold; return }
        if (-not $step.PSObject.Properties['Statement'] -or -not $step.Statement) { continue }
        # Said again: it is the most recent thing said once more (who "she" is depends on it), and written once
        $again = @($told | Where-Object { $_.Form -ceq $step.Statement.Form })
        if ($again.Count -gt 0) { [void] $told.Remove($again[0]); $told.Add($again[0]); continue }
        # Told in the place of what was told ("non, ma soeur habite a Paris"): what it takes back no longer counts, and
        # the journal says so
        if ($step.Statement.PSObject.Properties['Correcting'] -and $step.Statement.Correcting) {
            $all = @($told.ToArray()) + @((Get-LambekToldJournal).ToArray())
            $old = Find-LambekToldCorrected -Fact $step.Statement -Facts $all
            if ($old) {
                # (a thing of this conversation is in the journal too, as another line: both are taken back)
                foreach ($same in @($all | Where-Object { $_ -and "$($_.Core)" -ceq "$($old.Core)" -and -not ($_.PSObject.Properties['Replaced'] -and $_.Replaced) })) { Set-LambekToldReplaced -Fact $same -By $step.Statement }
                $step.Statement | Add-Member -NotePropertyName Replacing -NotePropertyValue $old -Force
            }
        }
        $told.Add($step.Statement)
        Write-LambekToldJournal -Fact $step.Statement
        [void] (Add-LambekBoardFact -Fact $step.Statement -Status 'told' -Source 'user')
    }
    while ($told.Count -gt 50) { $told.RemoveAt(0) }
}
