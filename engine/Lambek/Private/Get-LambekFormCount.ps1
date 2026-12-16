function Get-LambekFormCount {
    param([string] $Form)

    # How many simple types a form leaves
    if (-not $Form) { return 0 }
    return @($Form -split ' ').Count
}
