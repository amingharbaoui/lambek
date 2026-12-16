function Get-LambekProposerPath {
    param([string] $Path, [string] $AdapterPath)

    # The base comes with the module; the adapter of the user lives with what Lambek learned from that user
    if (-not $Path) { $Path = Join-Path $PSScriptRoot '../Data/proposer.json' }
    if (-not $AdapterPath) { $AdapterPath = Join-Path (Split-Path -Path $script:MemoryPath -Parent) 'proposer-adapter.json' }
    [pscustomobject]@{ Path = $Path; AdapterPath = $AdapterPath }
}
