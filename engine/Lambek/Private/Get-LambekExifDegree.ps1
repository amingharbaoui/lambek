function Get-LambekExifDegree {
    param(
        [object] $Entry,
        [scriptblock] $Reader
    )

    # Three fractions: degrees, minutes, seconds
    if (-not $Entry -or $Entry.Type -ne 5 -or $Entry.Count -lt 3) { return $null }
    $parts = foreach ($i in 0..2) {
        $numerator = & $Reader ($Entry.Place + 8 * $i) 4
        $denominator = & $Reader ($Entry.Place + 8 * $i + 4) 4
        if ($denominator -eq 0) { 0 } else { $numerator / $denominator }
    }
    return $parts[0] + $parts[1] / 60 + $parts[2] / 3600
}
