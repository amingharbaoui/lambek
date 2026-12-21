function Get-LambekEmojiTable {
    [CmdletBinding()]
    [OutputType([System.Collections.Generic.Dictionary[string, object]])]
    param(
        [Parameter(Mandatory)]
        [string] $Language
    )

    # The words of each emoji in a language (Data/Forms/<language>.emoji, from Unicode CLDR), read once
    if ($script:EmojiTables.ContainsKey($Language)) { return $script:EmojiTables[$Language] }
    $table = [System.Collections.Generic.Dictionary[string, object]]::new([StringComparer]::Ordinal)
    # (by their number: an ordered table would take a number as a place in it)
    $groups = [System.Collections.Generic.Dictionary[int, string]]::new()
    $path = Join-Path $PSScriptRoot "../Data/Forms/$Language.emoji"
    if (Test-Path -LiteralPath $path -PathType Leaf) {
        # (lines: "#group", its number, its name; then each emoji: the emoji, its group, its name, its keywords)
        foreach ($line in [IO.File]::ReadLines($path)) {
            if (-not $line -or ($line.StartsWith('#') -and -not $line.StartsWith("#group`t"))) { continue }
            $parts = $line.Split("`t")
            if ($parts[0] -eq '#group') {
                if ($parts.Count -ge 3) { $groups[[int] $parts[1]] = $parts[2] }
                continue
            }
            if ($parts.Count -lt 3) { continue }
            $table[$parts[0]] = [pscustomobject]@{ Emoji = $parts[0]; Group = [int] $parts[1]; Label = $parts[2]; Tags = @(if ($parts.Count -gt 3 -and $parts[3]) { $parts[3].Split(';') }) }
        }
    }
    # (the names of the groups go with the table, under a key no emoji has)
    $table['#groups'] = $groups
    $script:EmojiTables[$Language] = $table
    return $table
}
