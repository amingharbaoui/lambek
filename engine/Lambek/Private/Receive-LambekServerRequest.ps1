function Receive-LambekServerRequest {
    <#
    .SYNOPSIS
        The answer of a request started with Start-LambekServerRequest, or nothing while it is not there yet.
    .DESCRIPTION
        Returns the answer once the server gave it, and closes what the request had opened. Throws when the server
        said it could not (an error of ssh or of the session), or when its time is up: then the request is stopped.
        (A handle that already holds its Answer, or its Problem, gives it at once: that is how tests stand in for a
        server.)
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Handle
    )

    $name = $Handle.Server.Name
    if ($Handle.PSObject.Properties['Problem']) { throw $Handle.Problem }
    if ($Handle.PSObject.Properties['Answer']) { return $Handle.Answer }

    if ($Handle.PSObject.Properties['Process']) {
        $process = $Handle.Process
        if (-not $process.HasExited) {
            if ([datetime]::UtcNow -lt $Handle.Deadline) { return $null }
            $process.Kill($true)
            $process.Dispose()
            throw "$name did not answer in time."
        }
        try {
            $lines = @($Handle.Output.GetAwaiter().GetResult() -split "`r?`n" | Where-Object { $_.Trim() })
            if ($lines.Count -eq 0) {
                $said = ($Handle.Errors.GetAwaiter().GetResult() -split "`r?`n" | Where-Object { $_.Trim() }) -join ' '
                throw "$($name): $(if ($said) { $said } else { 'no answer' })"
            }
            return (ConvertFrom-LambekServerAnswer -Name $name -Text $lines[-1])
        }
        finally {
            $process.Dispose()
        }
    }

    $shell = $Handle.Shell
    if (-not $Handle.Pending.IsCompleted) {
        if ([datetime]::UtcNow -lt $Handle.Deadline) { return $null }
        $shell.Stop()
        $shell.Dispose()
        Remove-PSSession -Session $Handle.Session
        throw "$name did not answer in time."
    }
    try {
        $output = @($shell.EndInvoke($Handle.Pending))
        if ($shell.Streams.Error.Count -gt 0) { throw $shell.Streams.Error[0].ToString() }
        if ($output.Count -eq 0) { throw "$name gave no answer." }
        return (ConvertFrom-LambekServerAnswer -Name $name -Text ([string] $output[-1]))
    }
    finally {
        $shell.Dispose()
        Remove-PSSession -Session $Handle.Session
    }
}
