function Read-LambekJpeg {
    param(
        [byte[]] $Bytes,
        [int] $Length,
        [System.Collections.IDictionary] $Result
    )

    # Segments: FF marker, then a big-endian length
    $position = 2
    try {
        while ($position + 4 -le $Length) {
            if ($Bytes[$position] -ne 0xFF) { break }
            $marker = $Bytes[$position + 1]
            if ($marker -eq 0xFF) { $position++; continue }
            if ($marker -eq 0x01 -or ($marker -ge 0xD0 -and $marker -le 0xD8)) { $position += 2; continue }
            if ($marker -eq 0xDA -or $marker -eq 0xD9) { break }

            $segment = Read-LambekNumber -Bytes $Bytes -Offset ($position + 2) -Size 2 -BigEndian $true

            # EXIF block: "Exif" then a TIFF header
            if ($marker -eq 0xE1 -and $position + 10 -le $Length -and [System.Text.Encoding]::ASCII.GetString($Bytes, $position + 4, 4) -eq 'Exif') {
                Read-LambekExif -Bytes $Bytes -Start ($position + 10) -Result $Result
            }

            # Frame header: height, then width
            if ($marker -ge 0xC0 -and $marker -le 0xCF -and $marker -notin 0xC4, 0xC8, 0xCC) {
                $Result.Height = Read-LambekNumber -Bytes $Bytes -Offset ($position + 5) -Size 2 -BigEndian $true
                $Result.Width = Read-LambekNumber -Bytes $Bytes -Offset ($position + 7) -Size 2 -BigEndian $true
                break
            }
            $position += 2 + $segment
        }
    }
    catch {
        Write-Verbose "Incomplete JPEG header: $($_.Exception.Message)"
    }
}
