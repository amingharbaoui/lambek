function Get-LambekContraryOf {
    param([string] $Word, [string] $Language)

    # Every contrary learned of a word ("small": "big" and "large"), none when it has none
    $found = $null
    if ((Get-LambekAntonym -Language $Language).All.TryGetValue($Word, [ref] $found)) { return [string[]] @($found) }
    return [string[]] @()
}
