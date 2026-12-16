function Join-LambekServerName {
    # "WIN01", "WIN01 and LNX01", "WEB01, WEB02 and LNX01"
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]] $Names,

        [Parameter(Mandatory)]
        [string] $And
    )

    if ($Names.Count -le 1) { return ($Names -join '') }
    return (($Names[0..($Names.Count - 2)] -join ', ') + " $And " + $Names[-1])
}
