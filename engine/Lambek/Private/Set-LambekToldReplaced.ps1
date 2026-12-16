function Set-LambekToldReplaced {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes an object in memory only.')]
    [CmdletBinding()]
    param(
        # The older thing told, which no longer counts
        [Parameter(Mandatory)]
        [pscustomobject] $Fact,

        # The thing told now, whose line in the journal will name it
        [Parameter(Mandatory)]
        [pscustomobject] $By
    )

    $Fact | Add-Member -NotePropertyName Replaced -NotePropertyValue $true -Force
    $hash = $(if ($Fact.PSObject.Properties['Hash']) { "$($Fact.Hash)" } else { '' })
    if ($hash) { $By | Add-Member -NotePropertyName Replaces -NotePropertyValue $hash -Force }
    $told = Get-LambekTold
    $at = $told.IndexOf($Fact)
    if ($at -ge 0) { [void] $told.RemoveAt($at) }
    # (the same thing told has a line of its own in the journal, read as another thing: it is marked there too)
    if ($hash) {
        foreach ($line in (Get-LambekToldJournal)) {
            if ("$($line.Hash)" -eq $hash) { $line | Add-Member -NotePropertyName Replaced -NotePropertyValue $true -Force }
        }
    }
}
