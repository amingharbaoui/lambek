function Grant-LambekAccess {
    <#
    .SYNOPSIS
        Lets Lambek work in a folder of this computer, and in everything it holds, for good.
    .DESCRIPTION
        Lambek reads or changes nothing on this computer outside the folders you let it work in (and its own data
        folder). A request that needs another folder asks for it first. The access is kept until Revoke-LambekAccess
        takes it back, and each one is written to the audit log. It never goes beyond what Windows lets you do: a
        folder you may not read stays unread. Tests and benchmarks set LAMBEK_ACCESS=open to work everywhere.
    .EXAMPLE
        Grant-LambekAccess -Path $HOME\Documents
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string] $Path
    )

    if (-not [IO.Path]::IsPathFullyQualified($Path)) { $Path = Join-Path (Get-Location).ProviderPath $Path }
    $Path = [IO.Path]::GetFullPath($Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Container)) { throw "'$Path' is not a folder of this computer." }
    $root = [IO.Path]::GetPathRoot($Path)
    if ($Path -ne $root) { $Path = $Path.TrimEnd('\', '/') }

    $folders = @(Get-LambekAccessFolder)
    # (a folder already given, or inside one given, changes nothing)
    if (@($folders | Where-Object { Test-LambekPathInside -Path $Path -Folder $_.Path }).Count -gt 0) { return $folders | Where-Object { Test-LambekPathInside -Path $Path -Folder $_.Path } | Select-Object -First 1 }
    $added = [pscustomobject]@{ Path = $Path; Granted = [datetime]::UtcNow.ToString('o') }
    # (the folders inside the new one are held by it now)
    $kept = @($folders | Where-Object { -not (Test-LambekPathInside -Path $_.Path -Folder $Path) })
    if ($PSCmdlet.ShouldProcess($Path, 'Let Lambek work in this folder')) {
        Save-LambekAccessFolder -Folders (@($kept) + @($added))
        Write-LambekAudit -Path $script:AuditPath -EventName 'Granted' -Detail $Path
    }
    return $added
}
