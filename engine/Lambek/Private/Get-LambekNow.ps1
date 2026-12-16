function Get-LambekNow {
    # The time it is: tests set it, so that "yesterday" is the same day at every run
    if ($script:Now) { return [datetime] $script:Now }
    return [datetime]::Now
}
