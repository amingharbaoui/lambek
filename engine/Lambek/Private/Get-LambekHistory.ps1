function Get-LambekHistory {
    [CmdletBinding()]
    param()

    # What happened to past plans, one JSON line each, read once per session
    if ($null -ne $script:History) { return , $script:History }
    $entries = [System.Collections.Generic.List[object]]::new()
    if (Test-Path -LiteralPath $script:HistoryPath -PathType Leaf) {
        foreach ($line in [IO.File]::ReadLines($script:HistoryPath)) {
            if (-not $line.Trim()) { continue }
            try { $entries.Add(($line | ConvertFrom-Json -AsHashtable)) }
            catch { Write-Verbose "A line of the history could not be read: $($_.Exception.Message)" }
        }
    }
    $script:History = $entries
    return , $entries
}
