function Remove-LambekUserPack {
    # Takes away a pack the user wrote, by its file as it was found: only a folder of "packs", never a pack that came
    # with Lambek. The folder is moved, not deleted, to "removed" in the data folder, so it can be put back by hand
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'The folder is moved, never deleted.')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $File
    )

    $entry = $script:UserPacks.Found | Where-Object { $_.File -ceq $File } | Select-Object -First 1
    if (-not $entry) { throw 'This pack is not in your folder of packs.' }

    $folder = Split-Path -Path $entry.File -Parent
    if (Test-Path -LiteralPath $folder) {
        $removed = Join-Path (Split-Path -Path $script:UserPacks.Path -Parent) 'removed'
        $null = New-Item -Path $removed -ItemType Directory -Force
        $kept = Join-Path $removed "$(Split-Path -Path $folder -Leaf)-$(Get-Date -Format yyyyMMddHHmmssfff)"
        Move-Item -LiteralPath $folder -Destination $kept -ErrorAction Stop
    }
    Import-LambekUserPack
}
