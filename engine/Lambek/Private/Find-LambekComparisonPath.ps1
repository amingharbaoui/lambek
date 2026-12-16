function Find-LambekComparisonPath {
    param(
        [object[]] $Known,
        [string] $Of,
        [string] $From,
        [string] $To,
        # (more, not only as much: a way with at least one step that says more)
        [switch] $Strict,
        # (the language, whose contraries a step may be told with: "plus petit" read the other way round)
        [string] $Language
    )

    # The things told that lead from one more to another less, one after the other: what is more than one that is
    # more than a third is more than the third. The shortest way, found breadth first; nothing when there is none.
    # A step may say as much ("aussi grand que": at least as much): a way of such steps only says as much, and says
    # more as soon as one of its steps does (-Strict asks for that).
    # One done on a day before the day another did it did it before: a step of the two things told (Steps)
    $edges = [System.Collections.Generic.List[object]]::new()
    foreach ($entry in @($Known | Where-Object { $_.Item.Of -eq $Of -and $_.Item.Kind -eq 'compare' })) { $edges.Add($entry) }
    # One told more of the contrary ("Rex est plus petit que Max") is less of it, the other way round (Max is more grand
    # than Rex): a step turned, which keeps what was told (Turned)
    # (each contrary learned: "smaller" for "bigger" and for "larger")
    foreach ($contrary in @(if ($Language) { Get-LambekContraryOf -Word $Of -Language $Language })) {
        foreach ($entry in @($Known | Where-Object { $_.Item.Of -eq $contrary -and $_.Item.Kind -eq 'compare' })) {
            $turned = [pscustomobject]@{
                Kind = 'compare'; Of = $Of; Greater = $entry.Item.Smaller; Smaller = $entry.Item.Greater
                Said = $entry.Item.Said; Back = $entry.Item.Back; Several = $entry.Item.Several
                Equal = [bool] ($entry.Item.PSObject.Properties['Equal'] -and $entry.Item.Equal)
            }
            $edges.Add([pscustomobject]@{ Fact = $entry.Fact; Item = $turned; Turned = $entry.Item })
        }
    }
    # (asked before, the one of the earlier day first; asked after, the one of the later day)
    $timed = [regex]::Match($Of, '^time:(?<way>before|after):(?<done>.+)$')
    $days = @(if ($timed.Success) { $Known | Where-Object { $_.Item.Kind -eq 'dated' -and $_.Item.Of -eq "time:$($timed.Groups['done'].Value)" } })
    foreach ($early in $days) {
        foreach ($late in $days) {
            if ([string]::CompareOrdinal("$($early.Item.Day)", "$($late.Item.Day)") -ge 0 -or "$($early.Item.Who.Key)" -eq "$($late.Item.Who.Key)") { continue }
            $first = $(if ($timed.Groups['way'].Value -eq 'before') { $early } else { $late })
            $second = $(if ($timed.Groups['way'].Value -eq 'before') { $late } else { $early })
            $edges.Add([pscustomobject]@{ Fact = $early.Fact; Steps = @($early, $late); Item = [pscustomobject]@{ Kind = 'compare'; Of = $Of; Greater = $first.Item.Who; Smaller = $second.Item.Who } })
        }
    }
    # (each one reached, with whether a step that says more was on the way: "name:max|1")
    $more = { param($edge) -not ($edge.Item.PSObject.Properties['Equal'] -and $edge.Item.Equal) }
    $start = "$From|0"
    $came = @{ $start = $null }
    $queue = [System.Collections.Generic.Queue[string]]::new()
    $queue.Enqueue($start)
    while ($queue.Count -gt 0) {
        $state = $queue.Dequeue()
        $at, $flag = $state -split '\|(?=[01]$)'
        if ($at -eq $To -and ($flag -eq '1' -or -not $Strict)) {
            $path = [System.Collections.Generic.List[object]]::new()
            $step = $state
            while ($null -ne $came[$step]) { $path.Insert(0, $came[$step].Edge); $step = $came[$step].From }
            return , $path.ToArray()
        }
        foreach ($edge in @($edges | Where-Object { "$($_.Item.Greater.Key)" -eq $at })) {
            $next = "$($edge.Item.Smaller.Key)|$(if ($flag -eq '1' -or (& $more $edge)) { '1' } else { '0' })"
            if ($came.ContainsKey($next)) { continue }
            $came[$next] = [pscustomobject]@{ Edge = $edge; From = $state }
            $queue.Enqueue($next)
        }
    }
    return $null
}
