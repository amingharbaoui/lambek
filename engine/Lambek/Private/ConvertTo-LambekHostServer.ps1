function ConvertTo-LambekHostServer {
    # What each server of a plan answered, for its row in the app: its name, where it ended (Ready, Completed,
    # Unreachable, Skipped...), why when it did not, how many items it found, and whether it was left out before
    # (why a server did not, said in the language of the request: "Connection refused" is said as what it means)
    [CmdletBinding()]
    param([object[]] $Servers, [string] $Language = 'en')

    foreach ($server in @($Servers | Where-Object { $null -ne $_ })) {
        $count = 0
        foreach ($step in @($server.Steps)) { if ($step.PSObject.Properties['Count']) { $count += [int] $step.Count } }
        [ordered]@{
            name    = $server.Name
            status  = $server.Status
            reason  = ConvertTo-LambekReason -Text ([string] $server.Reason) -Language $Language
            count   = $count
            leftOut = [bool] ($server.PSObject.Properties['LeftOut'] -and $server.LeftOut)
            # (a server skipped because too many failed: how many did, out of how many, and how many might)
            failed  = $(if ($server.PSObject.Properties['Failed']) { [int] $server.Failed } else { 0 })
            of      = $(if ($server.PSObject.Properties['Of']) { [int] $server.Of } else { 0 })
            limit   = $(if ($server.PSObject.Properties['Limit']) { [int] $server.Limit } else { -1 })
        }
    }
}
