function Get-LambekSystemFolder {
    # Special folders of .NET that live inside the user folder, by their spoken name:
    # MyPictures is "pictures", LocalApplicationData is "local application data"
    $folders = [ordered]@{}
    $userFolder = [Environment]::GetFolderPath('UserProfile')
    if (-not $userFolder) { return $folders }

    foreach ($name in [Enum]::GetNames([Environment+SpecialFolder]) | Sort-Object) {
        $path = [Environment]::GetFolderPath($name, [Environment+SpecialFolderOption]::DoNotVerify)
        # Only folders of the user: never the system, the programs, or the folders shared by all users
        if (-not $path -or -not $path.StartsWith($userFolder + [IO.Path]::DirectorySeparatorChar)) { continue }

        $spoken = ($name -creplace '^My(?=[A-Z])', '' -creplace '(?<=[a-z])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z])', ' ').ToLowerInvariant()
        if (-not $folders.Contains($spoken)) { $folders[$spoken] = $name }
    }
    return $folders
}
