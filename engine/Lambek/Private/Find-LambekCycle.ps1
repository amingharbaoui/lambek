function Find-LambekCycle {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [int] $NodeCount,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $Edges
    )

    # Adjacency list
    $next = @{}
    for ($node = 0; $node -lt $NodeCount; $node++) {
        $next[$node] = [System.Collections.Generic.List[int]]::new()
    }
    foreach ($edge in $Edges) {
        $next[$edge.From].Add($edge.To)
    }

    # Tarjan (1972): strongly connected components
    $state = @{
        Counter    = 0
        Index      = @{}
        LowLink    = @{}
        Stack      = [System.Collections.Generic.Stack[int]]::new()
        OnStack    = [System.Collections.Generic.HashSet[int]]::new()
        Components = [System.Collections.Generic.List[object]]::new()
        Next       = $next
    }

    for ($node = 0; $node -lt $NodeCount; $node++) {
        if (-not $state.Index.ContainsKey($node)) {
            Invoke-LambekTarjanVisit -Node $node -State $state
        }
    }

    # A cycle is a component with several nodes, or a node that points to itself
    $cycles = [System.Collections.Generic.List[object]]::new()
    foreach ($component in $state.Components) {
        $isCycle = $component.Count -gt 1 -or $next[$component[0]].Contains($component[0])
        if ($isCycle) {
            $cycles.Add([int[]] @($component | Sort-Object))
        }
    }

    return , $cycles.ToArray()
}
