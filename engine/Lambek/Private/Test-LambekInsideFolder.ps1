function Test-LambekInsideFolder {
    # True when a path is a folder or the inside of another one; Windows paths ignore case, Linux paths do not
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [string] $Path,

        [Parameter(Mandatory)]
        [string] $Folder,

        [switch] $Windows
    )

    $separator = if ($Windows) { '\' } else { '/' }
    $comparison = if ($Windows) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
    return $Path.Equals($Folder, $comparison) -or $Path.StartsWith($Folder + $separator, $comparison)
}
