function Get-LambekCandidateCount {
    param(
        [hashtable] $Action,
        [System.Collections.IDictionary] $Values
    )

    # How many files the request could mean, read on the disk (0, 1 or 2 for "more"): -1 when it cannot tell
    $folder = $null
    foreach ($name in 'Source', 'Path') { if ($Values.Contains($name)) { $folder = [string] $Values[$name]; break } }
    if (-not $folder -or -not (Test-Path -LiteralPath $folder -PathType Container)) { return -1 }

    # As deep as the action looks, and only the kinds and extensions it keeps
    $options = [IO.EnumerationOptions]::new()
    $options.IgnoreInaccessible = $true
    $options.RecurseSubdirectories = @($Action.Template | Where-Object { $_ -match 'Get-ChildItem' -and $_ -match '-Recurse' }).Count -gt 0
    $extensions = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    if ($Values.Contains('Extension')) { $extensions.UnionWith([string[]] @($Values.Extension)) }
    if ($Values.Contains('Kind')) { foreach ($kind in @($Values.Kind)) { $extensions.UnionWith([string[]] @(Get-LambekKindExtension -Kind $kind)) } }

    $count = 0
    try {
        foreach ($file in [IO.Directory]::EnumerateFiles($folder, '*', $options)) {
            if ($extensions.Count -gt 0 -and -not $extensions.Contains([IO.Path]::GetExtension($file))) { continue }
            $count++
            if ($count -gt 1) { break }
        }
    }
    catch {
        return -1
    }
    return $count
}
