function Get-LambekMannerSuffix {
    # The ending that makes a word of manner of a language ("ment" of "rapidement", "ly" of "quickly"), learned from its
    # treebanks by tools/Learn-LambekMannerSuffix.ps1 and read from Data/Forms/<language>.manner. None when it has none
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string] $Language
    )

    $path = Join-Path $PSScriptRoot "../Data/Forms/$Language.manner"
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return }
    foreach ($line in [IO.File]::ReadAllLines($path)) {
        if ($line.Length -eq 0 -or $line.StartsWith('#')) { continue }
        ConvertTo-LambekNormalizedText -Text $line.Split([char] 9)[0]
    }
}
