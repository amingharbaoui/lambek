function Find-LambekNearServer {
    # A word written like a server name (letters and a number) that is no server of the inventory, and the server it
    # stands for: the same letters and number but for zeros ("LNX1" for LNX01), or one letter off ("WN01" for WIN01).
    # Nothing when there is none. A word of a path is never one
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string] $Text,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $Servers
    )

    $plain = { param($word) $word.ToUpperInvariant() -replace '(?<=\D)0+(?=\d)', '' }
    foreach ($chunk in [regex]::Matches($Text, '\S+')) {
        if ($chunk.Value -match '[\\/:]') { continue }
        $word = $chunk.Value -replace '^[\p{P}\p{S}]+|[\p{P}\p{S}]+$', ''
        if ($word.Length -lt 3 -or $word -notmatch '\d' -or $word -notmatch '\p{L}' -or @($Servers.Name) -contains $word) { continue }
        $best = $null
        foreach ($server in $Servers) {
            if ((& $plain $word) -eq (& $plain $server.Name)) { $best = $server.Name; break }
            if (-not $best -and (Measure-LambekEditDistance -Source $word.ToUpperInvariant() -Target $server.Name.ToUpperInvariant()).Distance -eq 1) { $best = $server.Name }
        }
        if ($best) { return [pscustomobject]@{ Word = $word; Server = $best } }
    }
}
