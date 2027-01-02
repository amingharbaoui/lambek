function Get-LambekSaidWord {
    # A word as the user wrote it, from the form it is read in, without accents or capitals: a question about a word shows
    # it as it was said
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Word
    )

    foreach ($found in [regex]::Matches($Text, "[\p{L}\p{M}\p{N}][\p{L}\p{M}\p{N}_'-]*")) {
        if ((ConvertTo-LambekNormalizedText -Text $found.Value) -eq $Word) { return $found.Value }
    }
    return $Word
}
