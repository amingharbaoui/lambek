function Get-LambekProposerModel {
    param([string] $Path, [string] $AdapterPath)

    # No file, no proposer: Lambek works as before
    $paths = Get-LambekProposerPath -Path $Path -AdapterPath $AdapterPath
    if (-not (Test-Path -LiteralPath $paths.Path -PathType Leaf)) { return $null }

    # Read once, and again only when one of the two files changed (or the adapter was removed)
    $stamp = Get-LambekProposerStamp -Path $paths.Path
    $stamp += '|' + (Get-LambekProposerStamp -Path $paths.AdapterPath)
    $cache = Get-Variable -Name ProposerCache -Scope Script -ValueOnly -ErrorAction Ignore
    if ($cache -and $cache.Stamp -eq $stamp) { return $cache.Model }

    $model = [LambekTransformer]::Load([System.IO.File]::ReadAllText($paths.Path))
    if (Test-Path -LiteralPath $paths.AdapterPath -PathType Leaf) {
        try {
            $adapter = [LambekAdapter]::Load([System.IO.File]::ReadAllText($paths.AdapterPath))
            # An adapter trained on another base means nothing on this one: it is left aside
            if ($adapter.Base -eq $model.Fingerprint()) { $model.Attach($adapter) }
            else { Write-Verbose 'The adapter of the proposer was trained on another base: it is not used.' }
        }
        catch {
            Write-Verbose "The adapter of the proposer could not be read: $($_.Exception.Message)"
        }
    }
    $script:ProposerCache = [pscustomobject]@{ Stamp = $stamp; Model = $model }
    return $model
}
