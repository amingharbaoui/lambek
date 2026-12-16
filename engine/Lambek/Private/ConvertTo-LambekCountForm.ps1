function ConvertTo-LambekCountForm {
    param([pscustomobject] $Item, [string] $Way = '')

    # How many, in the shape the checker reads: count(least|3|chat|noir), count(most|2|...), count(exactly|2|...);
    # asked and answered no: notleast (fewer than so many), notmost (more than so many), notexactly
    $subject = (@($Item.Subject.Atoms) | Sort-Object) -join '+'
    $predicate = (@($Item.Predicate.Atoms) | Sort-Object) -join '+'
    $least = $Item.Count.Least
    $most = $Item.Count.Most
    if (-not $Way) { $Way = $(if ($null -ne $least -and $null -ne $most -and $least -eq $most) { 'exactly' } elseif ($null -ne $least) { 'least' } else { 'most' }) }
    $value = $(if ($Way -match 'most') { $most } else { $least })
    return "count($Way|$value|$subject|$predicate)"
}
