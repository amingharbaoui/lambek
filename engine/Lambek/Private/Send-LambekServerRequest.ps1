function Send-LambekServerRequest {
    <#
    .SYNOPSIS
        Sends one request to the endpoint of a server and returns its answer.
    .DESCRIPTION
        Starts the request (Start-LambekServerRequest), then waits for its answer (Receive-LambekServerRequest). Many
        servers are asked at once by starting them all first: see Get-LambekServerAnswer.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Server,

        [Parameter(Mandatory)]
        [hashtable] $Request,

        [ValidateRange(1, 3600)]
        [int] $TimeoutSeconds = 60
    )

    $handle = Start-LambekServerRequest -Server $Server -Request $Request -Seconds ($TimeoutSeconds + 30)
    while ($true) {
        $answer = Receive-LambekServerRequest -Handle $handle
        if ($null -ne $answer) { return $answer }
        Start-Sleep -Milliseconds 50
    }
}
