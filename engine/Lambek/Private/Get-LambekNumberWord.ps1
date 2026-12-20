function Get-LambekNumberWord {
    # The words that say a number in a language, and the number each says, as Lambek writes a word ("dieciseis" 16,
    # "septante" 70): learned from the rules of Unicode CLDR by tools/Learn-LambekNumberWords.ps1, read from
    # Data/Forms/<language>.numbers. Empty when the language has none
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [string] $Language
    )

    if ($null -eq $script:NumberWordsOf) { $script:NumberWordsOf = @{} }
    if ($script:NumberWordsOf.ContainsKey($Language)) { return $script:NumberWordsOf[$Language] }
    $found = @{}
    $path = Join-Path $PSScriptRoot "../Data/Forms/$Language.numbers"
    if (Test-Path -LiteralPath $path) {
        foreach ($line in [IO.File]::ReadAllLines($path)) {
            if ($line.Length -eq 0 -or $line.StartsWith('#')) { continue }
            $parts = $line.Split([char] 9)
            if ($parts.Count -lt 2) { continue }
            $written = ConvertTo-LambekNormalizedText -Text $parts[0]
            if ($written -and -not $found.ContainsKey($written)) { $found[$written] = [long] $parts[1] }
        }
    }
    $script:NumberWordsOf[$Language] = $found
    return $found
}
