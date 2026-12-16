function Get-LambekItemKey {
    # What says an item is still the one that was simulated, for the hash of the state a yes was given on. A file: its
    # path, its size and its time. Anything else a step works on (a service, a process, a disk): its name, its state
    # and its id, never what moves all the time (memory, free space), so a reading is not refused for that
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [object] $Item
    )

    if (Test-LambekFileItem -Item $Item) { return "$($Item.FullName)|$($Item.Length)|$($Item.LastWriteTimeUtc.Ticks)" }
    $parts = foreach ($name in 'Name', 'Status', 'Id') {
        if ($Item.PSObject.Properties[$name]) { "$name=$($Item.$name)" }
    }
    return ($parts -join '|')
}
