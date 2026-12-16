function Start-LambekServerRequest {
    <#
    .SYNOPSIS
        Starts one request to the endpoint of a server, without waiting for its answer.
    .DESCRIPTION
        A Windows server is reached with PowerShell Remoting (WinRM) on its JEA endpoint "Lambek": the session can run
        Invoke-LambekEndpoint and nothing else, as the account JEA gives it. The request is passed as a parameter of
        that one command, never as a script. A Linux server is reached with SSH, where the server runs its endpoint and
        nothing else (ForceCommand); the request goes on standard input. What comes back is a handle that
        Receive-LambekServerRequest asks until the answer is there, or until Seconds have gone by.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Sends a request to the endpoint of a server, which checks it and simulates or runs only what was approved; nothing changes here.')]
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Server,

        [Parameter(Mandatory)]
        [hashtable] $Request,

        # How long the server has to answer, from now
        [ValidateRange(1, 3600)]
        [int] $Seconds = 90
    )

    $json = $Request | ConvertTo-Json -Depth 8 -Compress
    $deadline = [datetime]::UtcNow.AddSeconds($Seconds)
    switch ($Server.Transport) {
        'WinRM' {
            # (opening the session waits for the server, at most 15 seconds; the command itself runs on its own)
            $options = New-PSSessionOption -OpenTimeout ([Math]::Min(15, $Seconds) * 1000) -OperationTimeout ($Seconds * 1000)
            $session = New-PSSession -ComputerName $Server.Address -Port $Server.Port -ConfigurationName 'Lambek' -SessionOption $options -ErrorAction Stop
            $shell = [powershell]::Create()
            $shell.Runspace = $session.Runspace
            [void] $shell.AddCommand('Invoke-LambekEndpoint').AddParameter('Request', $json)
            return [pscustomobject]@{ Server = $Server; Deadline = $deadline; Session = $session; Shell = $shell; Pending = $shell.BeginInvoke() }
        }
        'SSH' {
            return (Start-LambekSshRequest -Server $Server -Json $json -Seconds $Seconds -Deadline $deadline)
        }
        default {
            throw "$($Server.Name) is reached with $($Server.Transport), which Lambek cannot do yet."
        }
    }
}
