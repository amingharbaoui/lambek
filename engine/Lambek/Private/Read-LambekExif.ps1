function Read-LambekExif {
    param(
        [byte[]] $Bytes,
        [int] $Start,
        [System.Collections.IDictionary] $Result
    )

    try {
        $bigEndian = [System.Text.Encoding]::ASCII.GetString($Bytes, $Start, 2) -eq 'MM'
        $read = { param($Offset, $Size) Read-LambekNumber -Bytes $Bytes -Offset ($Start + $Offset) -Size $Size -BigEndian $bigEndian }

        $main = Read-LambekExifFolder -Offset (& $read 4 4) -Reader $read
        $make = Get-LambekExifText -Bytes $Bytes -Start $Start -Entry $main[0x010F]
        $model = Get-LambekExifText -Bytes $Bytes -Start $Start -Entry $main[0x0110]
        if ($model -and $make -and -not $model.StartsWith($make, [StringComparison]::OrdinalIgnoreCase)) { $model = "$make $model" }
        if ($model -or $make) { $Result.Camera = if ($model) { $model } else { $make } }

        # Date taken, in the EXIF folder
        if ($main.ContainsKey(0x8769)) {
            $details = Read-LambekExifFolder -Offset $main[0x8769].Value -Reader $read
            $date = Get-LambekExifText -Bytes $Bytes -Start $Start -Entry $details[0x9003]
            $taken = [datetime]::MinValue
            if ($date -and [datetime]::TryParseExact($date, 'yyyy:MM:dd HH:mm:ss', [cultureinfo]::InvariantCulture, 'None', [ref] $taken)) {
                $Result.Taken = $taken
            }
        }

        # GPS position: degrees, minutes, seconds, and N/S or E/W
        if ($main.ContainsKey(0x8825)) {
            $gps = Read-LambekExifFolder -Offset $main[0x8825].Value -Reader $read
            $latitude = Get-LambekExifDegree -Entry $gps[2] -Reader $read
            $longitude = Get-LambekExifDegree -Entry $gps[4] -Reader $read
            if ($null -ne $latitude -and $null -ne $longitude) {
                if ((Get-LambekExifText -Bytes $Bytes -Start $Start -Entry $gps[1]) -eq 'S') { $latitude = -$latitude }
                if ((Get-LambekExifText -Bytes $Bytes -Start $Start -Entry $gps[3]) -eq 'W') { $longitude = -$longitude }
                $Result.Latitude = $latitude
                $Result.Longitude = $longitude
            }
        }
    }
    catch {
        Write-Verbose "Incomplete EXIF block: $($_.Exception.Message)"
    }
}
