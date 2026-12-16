function Get-LambekCodeTool {
    param([string[]] $Name)

    # The first of the names that is a program on this machine
    foreach ($candidate in $Name) {
        $found = @(Get-Command -Name $candidate -CommandType Application -ErrorAction SilentlyContinue)
        if ($found.Count -gt 0) { return $found[0].Source }
    }
    return $null
}
