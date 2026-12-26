function Get-LambekThing {
    # What Lambek learned of a noun (its lemma, folded): on how many pages it was the thing acted on (Pages), the share
    # of them where the thing had a path (Share, 0 to 1), and the actions of Lambek whose own command says it (Actions).
    # Learned from tldr-pages by tools/Learn-LambekThings.ps1. Nothing for a noun never met
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string] $Language,

        [Parameter(Mandatory)]
        [string] $Noun
    )

    if (-not $script:Things.ContainsKey($Language)) {
        $table = [Collections.Generic.Dictionary[string, object]]::new([StringComparer]::Ordinal)
        $path = Join-Path $PSScriptRoot "../Data/Forms/$Language.things.gz"
        if (Test-Path -LiteralPath $path -PathType Leaf) {
            $stream = [IO.Compression.GZipStream]::new([IO.File]::OpenRead($path), [IO.Compression.CompressionMode]::Decompress)
            $reader = [IO.StreamReader]::new($stream, [Text.Encoding]::UTF8)
            try {
                while ($null -ne ($line = $reader.ReadLine())) {
                    if ($line.Length -eq 0 -or $line[0] -eq '#') { continue }
                    $fields = $line.Split([char] 9)
                    if ($fields.Count -lt 4) { continue }
                    $table[$fields[0]] = [pscustomobject]@{ Pages = [int] $fields[1]; Share = [int] $fields[2] / 1000; Actions = @($fields[3].Split(',') | Where-Object { $_ }) }
                }
            }
            finally { $reader.Dispose(); $stream.Dispose() }
        }
        $script:Things[$Language] = $table
    }
    $thing = $null
    if ($script:Things[$Language].TryGetValue($Noun, [ref] $thing)) { return $thing }
}
