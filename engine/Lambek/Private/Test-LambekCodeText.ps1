function Test-LambekCodeText {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Value
    )

    # A line break never belongs to a path or a name, and no shell or compiler agrees on how to write one
    if ($Value -match '[\r\n\u0085\u2028\u2029]') { return 'it contains a line break' }
    if ($Value.Contains([string] [char] 0)) { return 'it contains a null character' }

    # Half of a character pair cannot be saved in a source file
    for ($i = 0; $i -lt $Value.Length; $i++) {
        $character = $Value[$i]
        if ([char]::IsHighSurrogate($character)) {
            if ($i + 1 -ge $Value.Length -or -not [char]::IsLowSurrogate($Value[$i + 1])) { return 'it is not valid Unicode text' }
            $i++
        }
        elseif ([char]::IsLowSurrogate($character)) { return 'it is not valid Unicode text' }
    }
    return $null
}
