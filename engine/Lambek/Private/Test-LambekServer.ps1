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

    # NotPrepared only for the exact signs of a missing endpoint: WinRM has no "Lambek" session configuration, SSH
    # does not let the key of this machine sign in, or the endpoint has no settings file. Any other problem is said
    # as it is, never guessed
    $status = 'Ready'
    $message = $null
    try {
        $answer = Send-LambekServerRequest -Server $Server -Request @{ Mode = 'Simulate'; Steps = @() } -TimeoutSeconds 20
        if ([string] $answer['Status'] -ne 'Ready') {
            $message = [string] $answer['Reason']
            $status = $(if ($message -like '*has no Lambek settings*') { 'NotPrepared' } else { 'Failed' })
        }
    }
    catch {
        $message = $_.Exception.Message
        $status = 'Unreachable'
        if ($message -like '*which Lambek cannot do yet*') { $status = 'NotSupported' }
        elseif ($message -like '*Lambek session configuration*') { $status = 'NotPrepared' }
        elseif ($message -like '*Permission denied (publickey*') { $status = 'NotPrepared' }
    }
    return [pscustomobject]@{ Name = $Server.Name; Status = $status; Message = $message }
}
