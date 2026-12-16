function Write-LambekAudit {
    # One entry of the audit log, on this machine, for this machine and for every server: when, what, which plan, which
    # step, on which server (empty for this machine), what came of it, who and from where. Each entry holds the hash of
    # the one before it, so a line changed or taken out breaks the chain (Test-LambekAudit)
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Path,

        [Parameter(Mandatory)]
        [ValidateSet('Simulated', 'Approved', 'Refused', 'StepCompleted', 'StepFailed', 'ServerFailed', 'Completed', 'Failed', 'Granted', 'Revoked')]
        [string] $EventName,

        [string] $PlanHash = '',

        [int] $Step = 0,

        [string] $Action = '',

        # The server of the inventory it happened on; empty for this machine
        [string] $Server = '',

        [string] $Detail = ''
    )

    # Folder
    $folder = Split-Path -Path $Path -Parent
    if ($folder -and -not (Test-Path -LiteralPath $folder)) {
        New-Item -Path $folder -ItemType Directory -Force | Out-Null
    }

    # Hash of the previous entry
    $previousHash = ''
    if (Test-Path -LiteralPath $Path) {
        $lastLine = Get-Content -LiteralPath $Path -Tail 1
        if ($lastLine) {
            $previousHash = ($lastLine | ConvertFrom-Json).Hash
        }
    }

    # Entry chained to the previous one
    $entry = [ordered]@{
        Time         = [datetime]::UtcNow.ToString('yyyy-MM-dd HH:mm:ss.fff') + ' UTC'
        Event        = $EventName
        PlanHash     = $PlanHash
        Step         = $Step
        Action       = $Action
        Server       = $Server
        Detail       = $Detail
        User         = [Environment]::UserName
        Machine      = [Environment]::MachineName
        PreviousHash = $previousHash
    }
    $entry.Hash = Get-LambekHash -Text ($entry | ConvertTo-Json -Compress)

    Add-Content -LiteralPath $Path -Value ($entry | ConvertTo-Json -Compress)
}
