function ConvertTo-LambekBenchText {
    # A reply or an expected text, compared the same way: lower case, no accents, straight apostrophes, single spaces
    [CmdletBinding()]
    param(
        [AllowEmptyString()]
        [AllowNull()]
        [string] $Text
    )

    if ([string]::IsNullOrWhiteSpace($Text)) { return '' }
    $decomposed = $Text.ToLowerInvariant().Normalize([Text.NormalizationForm]::FormD)
    $kept = [Text.StringBuilder]::new()
    foreach ($character in $decomposed.ToCharArray()) {
        if ([Globalization.CharUnicodeInfo]::GetUnicodeCategory($character) -ne [Globalization.UnicodeCategory]::NonSpacingMark) {
            [void] $kept.Append($character)
        }
    }
    $plain = $kept.ToString() -replace "[$([char] 0x2019)$([char] 0x2018)]", "'" -replace "[$([char] 0x00AB)$([char] 0x00BB)$([char] 0x201C)$([char] 0x201D)]", '"'
    return ($plain -replace '\s+', ' ').Trim()
}
