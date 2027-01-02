function Get-LambekServerState {
    # What an empty request to a server says of it, from its answer or from what went wrong. NotPrepared only for the
    # exact signs of a missing endpoint: WinRM has no "Lambek" session configuration, SSH does not let the key of this
    # machine sign in, or the endpoint has no settings file. Any other problem is said as it is, never guessed
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string] $Name,

        [hashtable] $Answer,

        [string] $Problem
    )

    $status = 'Ready'
    $message = $null
    if ($Answer) {
        if ([string] $Answer['Status'] -ne 'Ready') {
            $message = [string] $Answer['Reason']
            $status = $(if ($message -like '*has no Lambek settings*') { 'NotPrepared' } else { 'Failed' })
        }
    }
    else {
        $message = $Problem
        $status = 'Unreachable'
        if ($message -like '*which Lambek cannot do yet*') { $status = 'NotSupported' }
        elseif ($message -like '*Lambek session configuration*') { $status = 'NotPrepared' }
        elseif ($message -like '*Permission denied (publickey*') { $status = 'NotPrepared' }
    }
    return [pscustomobject]@{ Name = $Name; Status = $status; Message = $message }
}
