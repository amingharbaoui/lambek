function Test-LambekSaysWord {
    # Whether a text says one of these words, or runs of words, whatever their case and accents ("herstart" is in
    # "Herstart de service", not in "herstarten"). The judges read again only the sentences a word learned is in
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]] $Word
    )

    $plain = { param($said) " $([regex]::Replace((ConvertTo-LambekNormalizedText -Text $said), '[^\p{L}\p{N}]+', ' ').Trim()) " }
    $in = & $plain $Text
    foreach ($item in $Word) {
        if ([string]::IsNullOrWhiteSpace($item)) { continue }
        if ($in.Contains((& $plain $item), [StringComparison]::Ordinal)) { return $true }
    }
    return $false
}
