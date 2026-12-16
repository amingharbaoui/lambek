function Get-LambekKindPart {
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [string] $Kind
    )

    # The kinds with extensions under a kind of the taxonomy, through any depth: within(K, P) is the transitive
    # closure of isa(K, P) in Datalog, so a loop between two packs still ends
    $logic = [LambekLogic]::new()
    $parents = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($pack in $script:Packs.Values) {
        if (-not $pack.PSObject.Properties['Taxonomy'] -or -not $pack.Taxonomy) { continue }
        foreach ($parent in $pack.Taxonomy.Keys) {
            [void] $parents.Add($parent)
            foreach ($part in @($pack.Taxonomy[$parent])) { [void] $logic.Add('isa', [string[]] @($part, $parent)) }
        }
    }
    if (-not $parents.Contains($Kind)) { return [string[]] @() }
    $logic.Rules.AddRange((ConvertFrom-LambekLogic -Text 'within(K, P) :- isa(K, P). within(K, P) :- isa(K, Q), within(Q, P).'))
    $logic.Run()
    return [string[]] @($logic.Get('within') | Where-Object { $_[1] -eq $Kind -and -not $parents.Contains($_[0]) } | ForEach-Object { $_[0] } | Sort-Object -Unique)
}
