function Read-LambekAuditStep {
    # A step that reads the audit log ("show the log of LNX01"): the entries its script names, read by Lambek itself
    # with the values of the step, never by running the script, which is there to be read
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Step,

        [Parameter(Mandatory)]
        [string] $AuditPath
    )

    $values = $Step.Parameters
    $arguments = @{ Path = $AuditPath }
    if ($values.Contains('Server')) { $arguments.Server = [string[]] @($values['Server']) }
    if ($values.Contains('NewerThan')) { $arguments.Since = [datetime]::UtcNow - [timespan] $values['NewerThan'] }
    $count = 20
    if ($values.Contains('Count')) { $count = [int] $values['Count'] }

    foreach ($entry in @(Get-LambekAudit @arguments | Select-Object -Last $count)) {
        [pscustomobject]@{
            Time    = $entry.Time
            Server  = $entry.Server
            Event   = $entry.Event
            Step    = $entry.Step
            Action  = $entry.Action
            Detail  = $entry.Detail
            Trusted = $entry.Trusted
            Plan    = $entry.PlanHash
        }
    }
}
