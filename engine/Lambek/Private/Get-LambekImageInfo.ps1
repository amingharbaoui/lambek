function Get-LambekImageInfo {
    param([string] $Path)

    # The first 256 KB hold the header and the EXIF block
    $stream = [System.IO.File]::OpenRead($Path)
    try {
        $length = [int] [math]::Min($stream.Length, 262144)
        $bytes = [byte[]]::new($length)
        $read = 0
        while ($read -lt $length) {
            $count = $stream.Read($bytes, $read, $length - $read)
            if ($count -le 0) { break }
            $read += $count
        }
    }
    finally {
        $stream.Dispose()
    }
    if ($read -lt 12) { return $null }

    $result = [ordered]@{ Format = $null; Width = 0; Height = 0; Taken = $null; Camera = $null; Latitude = $null; Longitude = $null }
    $ascii = [System.Text.Encoding]::ASCII

    # PNG, GIF, BMP, WebP
    if ($bytes[0] -eq 0x89 -and $ascii.GetString($bytes, 1, 3) -eq 'PNG' -and $read -ge 24) {
        $result.Format = 'PNG'
        $result.Width = Read-LambekNumber -Bytes $bytes -Offset 16 -Size 4 -BigEndian $true
        $result.Height = Read-LambekNumber -Bytes $bytes -Offset 20 -Size 4 -BigEndian $true
    }
    elseif ($ascii.GetString($bytes, 0, 4) -eq 'GIF8') {
        $result.Format = 'GIF'
        $result.Width = Read-LambekNumber -Bytes $bytes -Offset 6 -Size 2 -BigEndian $false
        $result.Height = Read-LambekNumber -Bytes $bytes -Offset 8 -Size 2 -BigEndian $false
    }
    elseif ($ascii.GetString($bytes, 0, 2) -eq 'BM' -and $read -ge 26) {
        $result.Format = 'BMP'
        $result.Width = [BitConverter]::ToInt32($bytes, 18)
        $result.Height = [math]::Abs([BitConverter]::ToInt32($bytes, 22))
    }
    elseif ($ascii.GetString($bytes, 0, 4) -eq 'RIFF' -and $ascii.GetString($bytes, 8, 4) -eq 'WEBP' -and $read -ge 30) {
        $result.Format = 'WebP'
        $chunk = $ascii.GetString($bytes, 12, 4)
        if ($chunk -eq 'VP8X') {
            $result.Width = 1 + (Read-LambekNumber -Bytes $bytes -Offset 24 -Size 3 -BigEndian $false)
            $result.Height = 1 + (Read-LambekNumber -Bytes $bytes -Offset 27 -Size 3 -BigEndian $false)
        }
        elseif ($chunk -eq 'VP8 ') {
            $result.Width = (Read-LambekNumber -Bytes $bytes -Offset 26 -Size 2 -BigEndian $false) -band 0x3FFF
            $result.Height = (Read-LambekNumber -Bytes $bytes -Offset 28 -Size 2 -BigEndian $false) -band 0x3FFF
        }
        elseif ($chunk -eq 'VP8L') {
            $b0 = [int] $bytes[21]; $b1 = [int] $bytes[22]; $b2 = [int] $bytes[23]; $b3 = [int] $bytes[24]
            $result.Width = 1 + ((($b1 -band 0x3F) -shl 8) -bor $b0)
            $result.Height = 1 + ((($b3 -band 0x0F) -shl 10) -bor ($b2 -shl 2) -bor (($b1 -band 0xC0) -shr 6))
        }
    }
    elseif ($bytes[0] -eq 0xFF -and $bytes[1] -eq 0xD8) {
        $result.Format = 'JPEG'
        Read-LambekJpeg -Bytes $bytes -Length $read -Result $result
    }
    else {
        return $null
    }

    return [pscustomobject] $result
}
