function Invoke-LambekTarjanVisit {
    param(
        [int] $Node,
        [hashtable] $State
    )

    $State.Index[$Node] = $State.Counter
    $State.LowLink[$Node] = $State.Counter
    $State.Counter++
    $State.Stack.Push($Node)
    [void] $State.OnStack.Add($Node)

    foreach ($target in $State.Next[$Node]) {
        if (-not $State.Index.ContainsKey($target)) {
            Invoke-LambekTarjanVisit -Node $target -State $State
            $State.LowLink[$Node] = [math]::Min($State.LowLink[$Node], $State.LowLink[$target])
        }
        elseif ($State.OnStack.Contains($target)) {
            $State.LowLink[$Node] = [math]::Min($State.LowLink[$Node], $State.Index[$target])
        }
    }

    # Root of a component: pop it from the stack
    if ($State.LowLink[$Node] -eq $State.Index[$Node]) {
        $component = [System.Collections.Generic.List[int]]::new()
        do {
            $member = $State.Stack.Pop()
            [void] $State.OnStack.Remove($member)
            $component.Add($member)
        } while ($member -ne $Node)

        $State.Components.Add($component.ToArray())
    }
}
