function Read-LambekExifFolder {
    param(
        [long] $Offset,
        [scriptblock] $Reader
    )

    # Entries of 12 bytes: tag, type, count, and the value or where it is
    $sizes = @{ 1 = 1; 2 = 1; 3 = 2; 4 = 4; 5 = 8; 7 = 1; 9 = 4; 10 = 8 }
    $entries = @{}
    $count = & $Reader $Offset 2
    for ($i = 0; $i -lt $count; $i++) {
        $entry = $Offset + 2 + 12 * $i
        $type = [int] (& $Reader ($entry + 2) 2)
        $number = & $Reader ($entry + 4) 4
        $size = 4
        if ($sizes.ContainsKey($type)) { $size = $sizes[$type] * $number }
        $place = $entry + 8
        if ($size -gt 4) { $place = & $Reader ($entry + 8) 4 }

        $value = 0
        if ($type -eq 3) { $value = & $Reader ($entry + 8) 2 }
        elseif ($type -eq 4) { $value = & $Reader ($entry + 8) 4 }
        $entries[[int] (& $Reader $entry 2)] = [pscustomobject]@{ Type = $type; Count = $number; Place = $place; Value = $value }
    }
    return $entries
}
