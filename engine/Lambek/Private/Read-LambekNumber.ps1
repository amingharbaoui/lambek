function Read-LambekNumber {
    param(
        [byte[]] $Bytes,
        [int] $Offset,
        [int] $Size,
        [bool] $BigEndian
    )

    # Unsigned integer of 1 to 4 bytes
    if ($Offset -lt 0 -or $Offset + $Size -gt $Bytes.Length) { throw 'Outside the file header.' }
    [long] $value = 0
    for ($i = 0; $i -lt $Size; $i++) {
        $index = $Offset + $i
        if (-not $BigEndian) { $index = $Offset + $Size - 1 - $i }
        $value = ($value -shl 8) -bor $Bytes[$index]
    }
    return $value
}
