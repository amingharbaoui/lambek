function Get-LambekOpenParameter {
    param(
        [hashtable] $Action,
        [System.Collections.IDictionary] $Parameters,
        [string] $Language
    )

    # A required parameter first, then the one value that completes a set
    $check = Get-LambekMissingParameter -Action $Action -Parameters $Parameters -Language $Language
    $required = @($check.Missing | Where-Object { $_ -ne 'RequireOneOf' })
    if ($required.Count -gt 0) { return $required[0] }
    if ($check.Missing -notcontains 'RequireOneOf') { return $null }

    foreach ($set in $Action.RequireOneOf.Sets) {
        $absent = @($set | Where-Object { -not $Parameters.Contains($_) })
        if ($absent.Count -eq 1 -and $set.Count -gt 1) { return $absent[0] }
    }
    return $null
}
