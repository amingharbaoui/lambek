function Get-LambekConflict {
    param(
        [pscustomobject] $First,
        [pscustomobject] $Second
    )

    # Write then read, write then write, read then write
    foreach ($written in $First.Writes) {
        foreach ($used in @($Second.Reads) + @($Second.Writes)) {
            if (Test-LambekPathOverlap -PathA $written -PathB $used) {
                return "step $($First.Step) changes $written"
            }
        }
    }
    foreach ($read in $First.Reads) {
        foreach ($written in $Second.Writes) {
            if (Test-LambekPathOverlap -PathA $read -PathB $written) {
                return "step $($Second.Step) changes $written"
            }
        }
    }
    return $null
}
