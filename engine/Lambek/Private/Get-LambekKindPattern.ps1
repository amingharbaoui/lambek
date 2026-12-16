function Get-LambekKindPattern {
    [CmdletBinding()]
    [OutputType([string])]
    param()

    # Every word the packs give a kind of file ("photo", "musique", "picture"), singular or plural
    $names = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($pack in $script:Packs.Values) {
        foreach ($action in $pack.Actions) {
            foreach ($parameter in $action.Parameters) {
                if ($parameter.ContainsKey('Expand') -and $parameter.ContainsKey('Words')) { $names.UnionWith([string[]] @($parameter.Words.Keys)) }
            }
        }
    }
    if ($names.Count -eq 0) { return '(?!)' }
    return "(?:$(ConvertTo-LambekWordPattern -Names @($names)))s?"
}
