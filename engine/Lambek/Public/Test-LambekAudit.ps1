function Test-LambekAudit {
    <#
    .SYNOPSIS
        Checks that no entry of the audit log was changed or removed.
    .DESCRIPTION
        The audit log is one file on this machine, for this machine and for every server Lambek works on. Each entry
        holds the hash of the entry before it: the hash of each entry is computed again, and the chain is followed from
        the first line. The first line where it breaks is said; the lines after it can no longer be trusted. (The last
        lines taken off the end leave no trace in the chain itself: the count of entries says how many are left.)
    .PARAMETER Path
        The audit log; by default the one of Lambek (audit.jsonl in its data folder).
    .EXAMPLE
        Test-LambekAudit -Path ./audit.jsonl
    #>
    [CmdletBinding()]
    param(
        [string] $Path = $script:AuditPath
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        throw "Audit log not found: $Path"
    }

    $previousHash = ''
    $number = 0
    $brokenAt = $null

    foreach ($line in Get-Content -LiteralPath $Path) {
        if (-not $line) { continue }
        $number++

        # Recompute the hash of the entry without its own hash (a line that is no longer JSON breaks the chain there)
        try { $entry = $line | ConvertFrom-Json -AsHashtable }
        catch { $brokenAt = $number; break }
        $expected = [ordered]@{}
        foreach ($key in 'Time', 'Event', 'PlanHash', 'Step', 'Action', 'Server', 'Detail', 'User', 'Machine', 'PreviousHash') {
            # (the entries written before the servers came have no Server)
            if ($key -eq 'Server' -and -not $entry.ContainsKey('Server')) { continue }
            $expected[$key] = $entry[$key]
        }
        $hash = Get-LambekHash -Text ($expected | ConvertTo-Json -Compress)

        if ($entry.PreviousHash -ne $previousHash -or $entry.Hash -ne $hash) {
            $brokenAt = $number
            break
        }
        $previousHash = $entry.Hash
    }

    [pscustomobject]@{
        PSTypeName = 'Lambek.AuditCheck'
        IsValid    = $null -eq $brokenAt
        Entries    = $number
        BrokenAt   = $brokenAt
    }
}
