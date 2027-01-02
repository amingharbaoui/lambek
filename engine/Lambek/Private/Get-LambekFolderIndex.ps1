function Get-LambekFolderIndex {
    # The index of a folder the user let Lambek work in, brought up to date once per message (the files pack keeps the
    # same one, at the same place). Nothing for a folder that is gone
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Path,

        # Lambek's data folder, where the indexes are
        [Parameter(Mandatory)]
        [string] $Data
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Container)) { return $null }
    $key = "index`n$Path"
    if ($script:ReadCache.ContainsKey($key)) { return $script:ReadCache[$key] }
    $file = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($Path.ToLowerInvariant()))).Substring(0, 16)
    $index = [LambekFileIndex]::Refresh($Path, (Join-Path $Data "index/$file.txt"))
    $script:ReadCache[$key] = $index
    return $index
}
