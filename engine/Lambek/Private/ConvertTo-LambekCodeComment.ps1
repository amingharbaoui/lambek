function ConvertTo-LambekCodeComment {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text
    )

    # A comment stays on its line and shows what it holds: line breaks become spaces, invisible characters a "?"
    $builder = [System.Text.StringBuilder]::new()
    for ($i = 0; $i -lt $Text.Length; $i++) {
        $character = $Text[$i]
        if ([char]::IsSurrogate($character)) {
            $paired = [char]::IsHighSurrogate($character) -and $i + 1 -lt $Text.Length -and [char]::IsLowSurrogate($Text[$i + 1])
            if (-not $paired) { [void] $builder.Append('?'); continue }
            $rune = [System.Text.Rune]::new($character, $Text[$i + 1])
            $i++
        }
        else { $rune = [System.Text.Rune]::new($character) }

        if ($rune.Value -in 9, 10, 13) { [void] $builder.Append(' ') }
        elseif (Test-LambekCodeEscape -Rune $rune) { [void] $builder.Append('?') }
        else { [void] $builder.Append($rune.ToString()) }
    }
    return ($builder.ToString() -replace ' {2,}', ' ').Trim()
}
