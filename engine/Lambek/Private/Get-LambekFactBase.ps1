function Get-LambekFactBase {
    # What Lambek knows of the world (Data/Knowledge, written by tools/Get-LambekFacts.ps1), read once; nothing when
    # the file is not there. Its names are looked for in those of French, English and every language, and in those of
    # the language of the question when it is given (a German question finds "Vereinigte Staaten")
    param([string] $Language)
    if ($script:FactBase -eq $false) { return $null }
    if ($script:FactBase -isnot [LambekFacts]) {
        $path = Join-Path $PSScriptRoot '../Data/Knowledge/wikidata.facts.gz'
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { $script:FactBase = $false; return $null }
        $script:FactBase = [LambekLoading]::Facts([IO.Path]::GetFullPath($path))
    }
    $script:FactBase.Speaking = $(if ($Language) { $Language } else { $null })
    return $script:FactBase
}
