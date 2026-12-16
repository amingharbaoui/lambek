function Compare-LambekChoice {
    param([int[]] $First, [int[]] $Second)

    # Word by word, the first word first: the order the odometer used
    for ($x = 0; $x -lt [math]::Min($First.Count, $Second.Count); $x++) {
        if ($First[$x] -lt $Second[$x]) { return -1 }
        if ($First[$x] -gt $Second[$x]) { return 1 }
    }
    return $First.Count.CompareTo($Second.Count)
}
