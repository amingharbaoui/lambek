function Get-LambekProposerLabel {
    param([hashtable] $Case, [string[]] $Classes)

    # A request with a known action teaches that action; one Lambek must not understand teaches "none".
    # A request answered by a question has no known action and teaches nothing
    $status = [string] $Case.Expected.Status
    if ($status -eq 'Unknown') { return 'none' }
    if ($status -eq 'Ready' -and $Case.Expected.ContainsKey('Action') -and $Case.Expected.Action -in $Classes) { return [string] $Case.Expected.Action }
    return $null
}
