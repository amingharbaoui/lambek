function Start-LambekSshRequest {
    <#
    .SYNOPSIS
        Starts one request to the endpoint of a Linux server over SSH.
    .DESCRIPTION
        Uses the OpenSSH client of this machine (built into Windows 10 and 11) with its usual keys. Signing in never
        asks anything (BatchMode): a missing key is an error, never a password prompt. The first time, the key of the
        server is learned and kept in known_hosts; a different key later is refused. The request goes on standard
        input: the server runs its endpoint whatever command is asked (ForceCommand), so none is sent.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Starts ssh to send a request to the endpoint of a server, which checks it and simulates or runs only what was approved; nothing changes here.')]
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Server,

        [Parameter(Mandatory)]
        [string] $Json,

        [int] $Seconds = 90,

        [datetime] $Deadline = [datetime]::UtcNow.AddSeconds(90)
    )

    $ssh = Get-Command -Name 'ssh' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $ssh) { throw 'The OpenSSH client (ssh) is not on this machine. On Windows: Settings, Optional features, OpenSSH Client.' }

    $start = [System.Diagnostics.ProcessStartInfo]::new($ssh.Source)
    foreach ($argument in @('-T', '-p', [string] $Server.Port, '-o', 'BatchMode=yes', '-o', "ConnectTimeout=$([Math]::Min(15, $Seconds))",
            '-o', 'StrictHostKeyChecking=accept-new', '-l', $Server.User, $Server.Address)) {
        $start.ArgumentList.Add($argument)
    }
    $start.UseShellExecute = $false
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.StandardOutputEncoding = [System.Text.Encoding]::UTF8

    $process = [System.Diagnostics.Process]::Start($start)
    $output = $process.StandardOutput.ReadToEndAsync()
    $errors = $process.StandardError.ReadToEndAsync()
    $process.StandardInput.Write($Json)
    $process.StandardInput.Close()
    return [pscustomobject]@{ Server = $Server; Deadline = $Deadline; Process = $process; Output = $output; Errors = $errors }
}
