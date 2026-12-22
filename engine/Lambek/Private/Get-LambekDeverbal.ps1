function Get-LambekDeverbal {
    # The verb whose act a noun says ("eliminacion": "eliminar", "deletion": "delete"), learned from UniMorph by
    # tools/Learn-LambekDeverbal.ps1 and read from Data/Forms/<language>.deverbal.gz. Nothing for a word that is none,
    # or a language without the table
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string] $Language,

        [Parameter(Mandatory)]
        [string] $Word
    )

    if (-not $script:Deverbal.ContainsKey($Language)) {
        $table = [Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)
        $path = Join-Path $PSScriptRoot "../Data/Forms/$Language.deverbal.gz"
        if (Test-Path -LiteralPath $path -PathType Leaf) {
            $stream = [IO.Compression.GZipStream]::new([IO.File]::OpenRead($path), [IO.Compression.CompressionMode]::Decompress)
            $reader = [IO.StreamReader]::new($stream, [Text.Encoding]::UTF8)
            try {
                while ($null -ne ($line = $reader.ReadLine())) {
                    if ($line.Length -eq 0 -or $line[0] -eq '#') { continue }
                    $fields = $line.Split([char] 9)
                    if ($fields.Count -ge 2) { $table[$fields[0]] = $fields[1] }
                }
            }
            finally { $reader.Dispose(); $stream.Dispose() }
        }
        $script:Deverbal[$Language] = $table
    }
    $verb = $null
    if ($script:Deverbal[$Language].TryGetValue($Word, [ref] $verb)) { return $verb }
}
