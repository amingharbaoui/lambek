function Get-LambekLanguageToken {
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text
    )

    # The words that can tell a language: paths, addresses, quoted names and extensions are the same in every language
    # ("C:\Data" is not the Italian "data", nor "c" the French "c'")
    $plain = $Text -replace '"[^"]*"|\u00AB[^\u00BB]*\u00BB|\u201C[^\u201D]*\u201D', ' '
    $plain = $plain -replace '(?i)\b[a-z]:[\\/]\S*|\\\\\S+|(?<!\w)/\S+|https?://\S+|(?<!\w)~[\\/]\S*|(?<![\w.])\.[a-z0-9]{1,10}\b', ' '
    return [string[]] @((ConvertTo-LambekNormalizedText -Text $plain) -split '[^\p{L}\p{N}]+' | Where-Object { $_ })
}
