function Get-LambekAudit {
    <#
    .SYNOPSIS
        Reads the audit log: what Lambek did, on this machine and on each server, newest last.
    .DESCRIPTION
        The audit log is one file on this machine (audit.jsonl in the data folder of Lambek). Every simulation,
        approval, step and result is written there, for this machine and for every server of the inventory, each entry
        chained to the one before it by its hash. This reads its entries, and can keep only those of a server, of a
        plan, or of a time. The chain is checked as it is read: each entry says whether it can be trusted.
    .PARAMETER Path
        The audit log; by default the one of Lambek.
    .PARAMETER Server
        Only the entries of these servers (names of the inventory). "local" stands for this machine.
    .PARAMETER PlanHash
        Only the entries of this plan.
    .PARAMETER Since
        Only the entries written at this time or after it.
    .PARAMETER Last
        Only the last entries kept, at most this many.
    .EXAMPLE
        Get-LambekAudit -Server LNX01 -Last 20
    .EXAMPLE
        Get-LambekAudit -Since (Get-Date).AddDays(-1) | Where-Object Event -EQ 'StepFailed'
    #>
    [CmdletBinding()]
    [OutputType('Lambek.AuditEntry')]
    param(
        [string] $Path = $script:AuditPath,

        [string[]] $Server,

        [string] $PlanHash,

        [datetime] $Since,

        [ValidateRange(1, 100000)]
        [int] $Last
    )

    if (-not (Test-Path -LiteralPath $Path)) { return }

    # The chain: up to the first line where it breaks, every entry is trusted
    $check = Test-LambekAudit -Path $Path
    $number = 0
    $entries = foreach ($line in Get-Content -LiteralPath $Path) {
        if (-not $line) { continue }
        $number++
        try { $entry = $line | ConvertFrom-Json -AsHashtable }
        catch { continue }

        $where = $(if ($entry.ContainsKey('Server')) { [string] $entry.Server } else { '' })
        $time = [datetime]::MinValue
        [void] [datetime]::TryParseExact(([string] $entry.Time -replace ' UTC$'), 'yyyy-MM-dd HH:mm:ss.fff', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AssumeUniversal -bor [Globalization.DateTimeStyles]::AdjustToUniversal, [ref] $time)

        if ($Server -and ($(if ($where) { $where } else { 'local' })) -notin $Server) { continue }
        if ($PlanHash -and $entry.PlanHash -ne $PlanHash) { continue }
        if ($PSBoundParameters.ContainsKey('Since') -and $time -lt $Since.ToUniversalTime()) { continue }

        [pscustomobject]@{
            PSTypeName = 'Lambek.AuditEntry'
            Line       = $number
            Time       = $time
            Event      = [string] $entry.Event
            PlanHash   = [string] $entry.PlanHash
            Step       = [int] $entry.Step
            Action     = [string] $entry.Action
            Server     = $where
            Detail     = [string] $entry.Detail
            User       = [string] $entry.User
            Machine    = [string] $entry.Machine
            Trusted    = ($null -eq $check.BrokenAt -or $number -lt $check.BrokenAt)
        }
    }

    if ($Last) { $entries = @($entries) | Select-Object -Last $Last }
    $entries
}
