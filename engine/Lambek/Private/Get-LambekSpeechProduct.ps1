function Get-LambekSpeechProduct {
    param([object[]] $Choices)

    # Every way of taking one of each, in order
    $ways = [System.Collections.Generic.List[object[]]]::new()
    $ways.Add([object[]] @())
    foreach ($options in $Choices) {
        $next = [System.Collections.Generic.List[object[]]]::new()
        foreach ($way in $ways) { foreach ($option in @($options)) { $next.Add([object[]] (@($way) + @($option))) } }
        $ways = $next
    }
    foreach ($way in $ways) { , $way }
}
