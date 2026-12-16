function Add-LambekTrace {
    param(
        [System.Collections.Generic.List[object]] $Trace,
        [System.Diagnostics.Stopwatch] $Clock,
        [string] $Stage,
        [string] $Detail,
        [int] $Step = 0
    )

    $Trace.Add([pscustomobject]@{
            Stage        = $Stage
            Step         = $Step
            Detail       = $Detail
            Milliseconds = [math]::Round($Clock.Elapsed.TotalMilliseconds, 1)
        })
    $Clock.Restart()
}
