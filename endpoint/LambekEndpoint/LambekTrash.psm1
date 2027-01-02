#Requires -Version 7.2
# What was deleted last on this server goes back where it was. A deleted file waits in the trash under the time of its
# deletion, then the path it had: this module reads that path back, and only puts a file in a folder this server lets
# Lambek work in (LambekPlaces, set by the endpoint, which no script can change), never in a protected one and never
# over a file that is there

Set-StrictMode -Version Latest

function Get-LambekDeletedFile {
    <#
    .SYNOPSIS
        The files deleted last, each with the place it had (Place).
    .EXAMPLE
        Get-LambekDeletedFile -Trash /var/lib/lambek/trash
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string] $Trash
    )

    $batch = Get-ChildItem -LiteralPath $Trash -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^\d{8}-\d{6}$' -and (Get-ChildItem -LiteralPath $_.FullName -File -Recurse) } | Sort-Object -Property Name | Select-Object -Last 1
    if (-not $batch) { return }
    foreach ($file in Get-ChildItem -LiteralPath $batch.FullName -File -Recurse) {
        $place = $file.FullName.Substring($batch.FullName.Length).TrimStart('\', '/')
        if (-not $IsWindows) { $place = "/$place" }
        elseif ($place -match '^[A-Za-z]\\') { $place = $place.Substring(0, 1) + ':' + $place.Substring(1) }
        else { $place = "\\$place" }
        # (said by the place it goes back to: that is what the user is shown, and what was approved)
        [pscustomobject]@{ FullName = $place; Name = $file.Name; Extension = $file.Extension; Length = $file.Length; LastWriteTimeUtc = $file.LastWriteTimeUtc; Waits = $file.FullName }
    }
}

function Restore-LambekDeletedFile {
    <#
    .SYNOPSIS
        Puts deleted files back where they were. -WhatIf says them without moving anything.
    .EXAMPLE
        Get-LambekDeletedFile -Trash $trash | Restore-LambekDeletedFile
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [pscustomobject] $InputObject
    )

    begin {
        $places = Get-Variable -Name LambekPlaces -Scope Global -ValueOnly -ErrorAction Stop
        $separator = $(if ($IsWindows) { '\' } else { '/' })
        $comparison = $(if ($IsWindows) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal })
        $inside = { param($Path, $Folders) @($Folders | Where-Object { $Path.StartsWith($_ + $separator, $comparison) }).Count -gt 0 }
    }
    process {
        $place = [string] $InputObject.FullName
        if ($place -match '(^|[\\/])\.\.([\\/]|$)' -or -not (& $inside $place $places.Roots) -or (& $inside $place $places.Protected)) { throw "$place is not in a folder Lambek may work in here." }
        # (only what waits in the trash is moved)
        if (-not (& $inside ([string] $InputObject.Waits) @($places.Trash))) { throw "$($InputObject.Name) is not in the trash." }
        if (Test-Path -LiteralPath $place) { throw "$place is there again: nothing is put over it." }
        if ($PSCmdlet.ShouldProcess($place, 'Put back')) {
            $folder = Split-Path -Path $place -Parent
            if (-not (Test-Path -LiteralPath $folder)) { New-Item -ItemType Directory -Path $folder -Force | Out-Null }
            Move-Item -LiteralPath $InputObject.Waits -Destination $place
        }
        $InputObject | Select-Object -Property FullName, Name, Extension, Length, LastWriteTimeUtc
    }
}

Export-ModuleMember -Function Get-LambekDeletedFile, Restore-LambekDeletedFile
