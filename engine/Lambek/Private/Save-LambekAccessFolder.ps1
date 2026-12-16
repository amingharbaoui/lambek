function Save-LambekAccessFolder {
    # Writes the folders Lambek may work in: to another name first, so a crash never leaves half a list
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $Folders
    )

    $folder = Split-Path -Path $script:AccessPath -Parent
    if (-not (Test-Path -LiteralPath $folder)) { New-Item -Path $folder -ItemType Directory -Force | Out-Null }
    if ($PSCmdlet.ShouldProcess($script:AccessPath, 'Save the folders Lambek may work in')) {
        $temporary = "$script:AccessPath.$PID"
        ConvertTo-Json -InputObject @($Folders | ForEach-Object { [ordered]@{ Path = $_.Path; Granted = $_.Granted } }) -Depth 3 |
            Set-Content -LiteralPath $temporary -Encoding utf8
        Move-Item -LiteralPath $temporary -Destination $script:AccessPath -Force
    }
}
