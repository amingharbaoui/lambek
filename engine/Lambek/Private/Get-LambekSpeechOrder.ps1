function Get-LambekSpeechOrder {
    param([object[]] $Reasons, [pscustomobject] $Conclusion)

    # The reasons in the order of the reasoning: first what is said of the one the answer is about, then each rule
    # whose kind is already reached ("Minou est un chat", "les chats sont des felins", "les felins sont des animaux").
    # Among those that can come next, the first told
    $reached = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    if (-not $Conclusion.Individual -and $Conclusion.Subject) { foreach ($atom in $Conclusion.Subject.Atoms) { [void] $reached.Add($atom) } }
    $left = [System.Collections.Generic.List[object]]::new($Reasons)
    while ($left.Count -gt 0) {
        $next = $null
        foreach ($reason in $left) {
            $item = $reason.Item
            if ($item.Individual) { $next = $reason; break }
            if ($item.Subject -and @($item.Subject.Atoms | Where-Object { -not $reached.Contains($_) }).Count -eq 0) { $next = $reason; break }
        }
        if (-not $next) { $next = $left[0] }
        [void] $left.Remove($next)
        foreach ($atom in @($next.Item.Predicate.Atoms)) { [void] $reached.Add($atom) }
        $next
    }
}
