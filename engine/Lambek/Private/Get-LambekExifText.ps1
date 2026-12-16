function Get-LambekExifText {
    param(
        [byte[]] $Bytes,
        [int] $Start,
        [object] $Entry
    )

    if (-not $Entry -or $Entry.Type -ne 2 -or $Entry.Count -lt 1) { return $null }
    $from = $Start + $Entry.Place
    if ($from + $Entry.Count -gt $Bytes.Length) { return $null }
    return [System.Text.Encoding]::ASCII.GetString($Bytes, $from, $Entry.Count).Trim([char] 0, ' ')
}
