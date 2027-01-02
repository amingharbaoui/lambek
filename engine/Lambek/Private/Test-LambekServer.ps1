function Test-LambekServer {
    <#
    .SYNOPSIS
        Says whether Lambek can reach a server and its endpoint: Ready, NotPrepared (the server answers but has no
        Lambek endpoint yet), Failed (the endpoint answers with a problem), Unreachable, or NotSupported (a kind of
        server Lambek cannot reach yet). The message is the error as it came.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Server
    )

    try { $answer = Send-LambekServerRequest -Server $Server -Request @{ Mode = 'Simulate'; Steps = @() } -TimeoutSeconds 20 }
    catch { return Get-LambekServerState -Name $Server.Name -Problem $_.Exception.Message }
    return Get-LambekServerState -Name $Server.Name -Answer $answer
}
