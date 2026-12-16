function Remove-LambekCodeFolder {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Only removes the temporary folder made by New-LambekCodeFolder.')]
    param([string] $Path)

    try {
        if ([System.IO.Directory]::Exists($Path)) { [System.IO.Directory]::Delete($Path, $true) }
    }
    catch {
        Write-Verbose "The temporary folder $Path could not be removed: $($_.Exception.Message)"
    }
}
