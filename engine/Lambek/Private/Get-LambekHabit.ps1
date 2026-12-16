function Get-LambekHabit {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $ActionId,

        [Parameter(Mandatory)]
        [string] $Name,

        [datetime] $Now = [datetime]::UtcNow
    )

    # A value becomes a habit after about three recent uses, and only when it clearly beats every other value
    $counts = @{}
    $entries = Get-LambekHistory
    foreach ($entry in $entries) {
        if ($entry.Action -ne $ActionId -or -not $entry.Habits -or -not $entry.Habits.Contains($Name)) { continue }
        $value = [string] $entry.Habits[$Name]
        $counts[$value] = $counts[$value] + (Get-LambekMemoryWeight -Time $entry.Time -Now $Now)
    }
    $ranked = @($counts.GetEnumerator() | Sort-Object @{ Expression = 'Value'; Descending = $true }, @{ Expression = 'Key' })
    if ($ranked.Count -eq 0 -or $ranked[0].Value -lt 2.5) { return $null }
    if ($ranked.Count -gt 1 -and $ranked[0].Value -lt 2 * $ranked[1].Value) { return $null }
    return $ranked[0].Key
}
