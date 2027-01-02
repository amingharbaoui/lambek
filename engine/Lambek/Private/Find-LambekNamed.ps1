function Find-LambekNamed {
    # Where a file or a folder of this name is, in the folders the user let Lambek work in, by their index: the full
    # paths. A file said without its extension ("le fichier budget") is one whose name is that before its extension.
    # Nothing where every folder is open (tests, benchmarks), or none was given: Lambek then asks, as before
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [string] $Name,

        [switch] $Folder,

        # A file whose name holds this one ("cv" in "cv-2026.pdf"), as a file looked for by a part of its name
        [switch] $Part
    )

    if ($env:LAMBEK_ACCESS -eq 'open' -or $Name -match '[\\/:*?"<>|]') { return @() }
    $key = "named`n$Folder`n$Part`n$Name"
    if ($script:ReadCache.ContainsKey($key)) { return @($script:ReadCache[$key]) }

    $whole = [IO.Path]::HasExtension($Name)
    $inside = $(if ($Part) { [regex]::new((Get-LambekNamePattern -Name $Name -Part), 'IgnoreCase') })
    $comparison = [System.StringComparison]::OrdinalIgnoreCase
    $data = Split-Path -Path $script:AccessPath -Parent
    $found = [System.Collections.Generic.List[string]]::new()
    foreach ($given in @(Get-LambekAccessFolder | ForEach-Object { $_.Path })) {
        $index = Get-LambekFolderIndex -Path $given -Data $data
        if (-not $index) { continue }
        if ($Folder) {
            foreach ($path in $index.Folders) { if ([string]::Equals([IO.Path]::GetFileName($path), $Name, $comparison)) { $found.Add($path) } }
            continue
        }
        foreach ($path in $index.Files) {
            $file = [IO.Path]::GetFileName($path)
            if (-not ($inside -and $inside.IsMatch($file)) -and -not ([string]::Equals($file, $Name, $comparison) -or (-not $whole -and [string]::Equals([IO.Path]::GetFileNameWithoutExtension($file), $Name, $comparison)))) { continue }
            # (gone since, or hidden: never said to be there)
            $item = [IO.FileInfo]::new($path)
            if ($item.Exists -and -not ($item.Attributes -band [IO.FileAttributes]::Hidden)) { $found.Add($path) }
        }
    }
    $result = [string[]] @($found | Select-Object -Unique)
    $script:ReadCache[$key] = $result
    return $result
}
