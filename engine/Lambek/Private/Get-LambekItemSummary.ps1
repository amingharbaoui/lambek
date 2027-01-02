function Get-LambekItemSummary {
    [CmdletBinding()]
    param(
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]] $Items
    )

    # What a step worked on, in numbers: files and folders, their size, the largest and the newest
    $read = [LambekFileItems]::Read($Items)
    if ($read) {
        return [pscustomobject]@{
            Files      = $read.Names.Count
            Folders    = 0
            Bytes      = $read.Bytes
            Largest    = [pscustomobject]@{ Name = $read.LargestName; Bytes = $read.LargestBytes }
            Newest     = [pscustomobject]@{ Name = $read.NewestName; When = $read.NewestWhen }
            Extensions = $read.Extensions
        }
    }

    # (folders, or files and folders together)
    $files = 0
    $folders = 0
    $bytes = 0L
    $largest = $null
    $newest = $null
    $extensions = [System.Collections.Generic.SortedDictionary[string, int]]::new([System.StringComparer]::Ordinal)
    foreach ($item in @($Items | Where-Object { $null -ne $_ })) {
        $isFolder = $item -is [System.IO.DirectoryInfo] -or ($item.PSObject.Properties['PSIsContainer'] -and $item.PSIsContainer)
        if ($isFolder) { $folders++; continue }
        $files++
        $length = 0L
        if ($item.PSObject.Properties['Length'] -and $item.Length -is [long]) { $length = $item.Length }
        $bytes += $length
        $name = [string] $item
        if ($item.PSObject.Properties['Name']) { $name = [string] $item.Name }
        # Ties go to the smaller name, so the same files always give the same sentence
        if (-not $largest -or $length -gt $largest.Bytes -or ($length -eq $largest.Bytes -and [string]::CompareOrdinal($name, $largest.Name) -lt 0)) {
            $largest = [pscustomobject]@{ Name = $name; Bytes = $length }
        }
        if ($item.PSObject.Properties['LastWriteTime']) {
            $when = [datetime] $item.LastWriteTime
            if (-not $newest -or $when -gt $newest.When -or ($when -eq $newest.When -and [string]::CompareOrdinal($name, $newest.Name) -lt 0)) {
                $newest = [pscustomobject]@{ Name = $name; When = $when }
            }
        }
        $extension = [System.IO.Path]::GetExtension($name).ToLowerInvariant()
        if ($extension) { $extensions[$extension] = 1 + $(if ($extensions.ContainsKey($extension)) { $extensions[$extension] } else { 0 }) }
    }

    [pscustomobject]@{
        Files      = $files
        Folders    = $folders
        Bytes      = $bytes
        Largest    = $largest
        Newest     = $newest
        Extensions = $extensions
    }
}
