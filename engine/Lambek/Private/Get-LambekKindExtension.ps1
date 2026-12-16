function Get-LambekKindExtension {
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [string] $Kind
    )

    # A kind made of other kinds ("media") has the extensions of each of its parts
    $parts = @(Get-LambekKindPart -Kind $Kind)
    if ($parts.Count -gt 0) {
        $all = foreach ($part in $parts) { Get-LambekKindExtension -Kind $part }
        return [string[]] @($all | Sort-Object -Unique)
    }

    # The standard list of the packs always counts, the machine only adds more,
    # and never an extension a pack gives to another kind (".csv" stays text even when a spreadsheet claims it)
    $extensions = [System.Collections.Generic.List[string]]::new()
    $elsewhere = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($pack in $script:Packs.Values) {
        foreach ($name in $pack.Kinds.Keys) {
            if ($name -eq $Kind) { $extensions.AddRange([string[]] @($pack.Kinds[$name])) }
            else { $elsewhere.UnionWith([string[]] @($pack.Kinds[$name])) }
        }
    }
    $system = (Get-LambekSystemVocabulary).Kinds
    if ($system.ContainsKey($Kind)) {
        foreach ($extension in $system[$Kind]) {
            if (-not $elsewhere.Contains($extension)) { $extensions.Add($extension) }
        }
    }
    if ($extensions.Count -eq 0) { return [string[]] @() }
    return [string[]] @($extensions | ForEach-Object { $_.ToLowerInvariant() } | Sort-Object -Unique)
}
