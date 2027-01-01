function Get-LambekFileReport {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string[]] $Path,

        [Parameter(Mandatory)]
        [string] $Language
    )

    $answer = (Get-LambekLexicon -Language $Language).Answer
    $texts = $answer.Files
    $culture = [cultureinfo]::GetCultureInfo($texts.Culture)
    $lines = [System.Collections.Generic.List[string]]::new()

    foreach ($item in $Path) {
        $name = Split-Path -Path $item -Leaf
        if (-not (Test-Path -LiteralPath $item)) {
            $lines.Add(($texts.Missing -f $item))
            continue
        }

        # Folders: how many items, and when they last changed
        $info = Get-Item -LiteralPath $item -Force
        $changed = Format-LambekDay -Day $info.LastWriteTime -Language $Language -Pattern $texts.DateFormat -Culture $culture
        if ($info.PSIsContainer) {
            $count = @(Get-ChildItem -LiteralPath $item -Force -ErrorAction SilentlyContinue).Count
            $lines.Add(($texts.Folder -f $name, $count, $changed))
            continue
        }

        $size = Format-LambekHumanValue -Name 'Size' -Value ([long] $info.Length) -Units $answer.Units
        $extension = $info.Extension.TrimStart('.').ToLowerInvariant()

        # Images: pixel size from the header, then what the camera wrote
        $image = Get-LambekImageInfo -Path $item
        if ($image) {
            if ($image.Width -gt 0) { $lines.Add(($texts.Image -f $name, $image.Format, $image.Width, $image.Height, $size, $changed)) }
            else { $lines.Add(($texts.ImageNoSize -f $name, $image.Format, $size, $changed)) }

            $taken = $null
            if ($image.Taken) { $taken = Format-LambekDay -Day $image.Taken -Language $Language -Pattern $texts.DateFormat -Culture $culture }
            if ($taken -and $image.Camera) { $lines.Add(($texts.TakenWith -f $taken, $image.Camera)) }
            elseif ($taken) { $lines.Add(($texts.Taken -f $taken)) }
            elseif ($image.Camera) { $lines.Add(($texts.Camera -f $image.Camera)) }

            if ($null -ne $image.Latitude) {
                $latitude = '{0:0.0000}{2} {1}' -f [math]::Abs($image.Latitude), $(if ($image.Latitude -ge 0) { 'N' } else { 'S' }), [char] 0x00B0
                $longitude = '{0:0.0000}{2} {1}' -f [math]::Abs($image.Longitude), $(if ($image.Longitude -ge 0) { 'E' } else { 'W' }), [char] 0x00B0
                $lines.Add(($texts.Location -f $latitude.Replace(',', '.'), $longitude.Replace(',', '.')))
            }
            continue
        }

        # Text: number of lines
        if ($extension -in $script:TextExtensions -and $info.Length -le 50MB) {
            $count = 0
            foreach ($line in [System.IO.File]::ReadLines($info.FullName)) { $count++ }
            $lines.Add(($texts.Text -f $name, $count, $size, $changed))
            continue
        }

        # PDF: number of pages
        if ($extension -eq 'pdf' -and $info.Length -le 20MB) {
            $content = [System.Text.Encoding]::Latin1.GetString([System.IO.File]::ReadAllBytes($info.FullName))
            $pages = [regex]::Matches($content, '/Type\s*/Page(?![a-zA-Z])').Count
            if ($pages -gt 0) {
                $lines.Add(($texts.Pdf -f $name, $pages, $size, $changed))
                continue
            }
        }

        $kind = $extension.ToUpperInvariant()
        if (-not $kind) { $kind = '?' }
        $lines.Add(($texts.Other -f $name, $kind, $size, $changed))
    }

    # What Lambek can do next
    if ($Path.Count -gt 1) { $lines.Add($texts.NextMany) }
    else { $lines.Add($texts.Next) }
    return $lines -join "`n"
}
