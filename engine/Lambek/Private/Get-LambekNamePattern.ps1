function Get-LambekNamePattern {
    # A name said without its extension ("le fichier budget"), as a pattern of file names: what stands before the
    # extension, or a part of the name when files are only looked for (-Part). A short one is never looked for inside a
    # word: "cv" is not in "recv.log"
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string] $Name,

        [switch] $Part
    )

    $plain = [regex]::Escape($Name)
    if (-not $Part) { return "^$plain(\.[^.]*)?$" }
    if ($Name.Length -gt 3) { return $plain }
    return "(?<!\p{L})$plain(?!\p{L})"
}
