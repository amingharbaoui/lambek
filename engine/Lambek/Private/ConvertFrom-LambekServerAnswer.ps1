function ConvertFrom-LambekServerAnswer {
    # The answer of a server's endpoint, read from its JSON. Anything else (a page of a proxy, a message of the
    # system, half an answer) is never taken for one, and is said in words a person can act on
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [string] $Name,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text
    )

    $answer = $null
    try { $answer = $Text | ConvertFrom-Json -AsHashtable -ErrorAction Stop }
    catch { $answer = $null }
    if ($answer -isnot [hashtable] -or -not $answer.ContainsKey('Status')) {
        throw "$Name answered, but not as the Lambek endpoint does: is the endpoint installed there?"
    }
    return $answer
}
