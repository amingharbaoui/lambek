function Expand-LambekPath {
    param([string] $Text)

    # %NAME%, $env:NAME, $HOME, and ~ become the real folder
    $userFolder = [Environment]::GetFolderPath('UserProfile')
    $path = [regex]::Replace($Text, '%(?<n>[A-Za-z_]+)%|\$env:(?<n>[A-Za-z_]+)', {
            param($found)
            $value = [Environment]::GetEnvironmentVariable($found.Groups['n'].Value)
            if ($value) { $value } else { $found.Value }
        })
    if ($path -match '^(\$HOME|~)(?=$|[\\/])') {
        $path = $userFolder + $path.Substring($Matches[1].Length)
    }
    # A drive written with forward slashes (C:/Temp) is the same folder as C:\Temp
    if ($path -match '^[A-Za-z]:/') { $path = $path.Replace('/', '\') }

    # "Desktop/test", "Documents\cours": a folder of the user, and what is in it
    if ($path -match '^(?<first>[\p{L} ]+)[\\/](?<rest>[^\\/].*)$') {
        $head = $Matches['first']
        $rest = $Matches['rest']
        $first = Expand-LambekPath -Text $head
        if ($first -ne $head) {
            $separator = [IO.Path]::DirectorySeparatorChar
            return $first.TrimEnd('\', '/') + $separator + ($rest -replace '[\\/]', $separator)
        }
        return $path
    }

    # Folder names like Desktop or Documents become the folder of the user
    $name = (ConvertTo-LambekNormalizedText -Text $path) -replace '\s+', ' '
    $known = Get-LambekKnownFolder
    if ($known.ContainsKey($name)) {
        $special = $known[$name]
        if ($special -eq 'Downloads') { return Join-Path $userFolder 'Downloads' }
        $folder = [Environment]::GetFolderPath($special, [Environment+SpecialFolderOption]::DoNotVerify)
        if (-not $folder) { $folder = Join-Path $userFolder $special.Replace('My', '') }
        return $folder
    }
    return $path
}
