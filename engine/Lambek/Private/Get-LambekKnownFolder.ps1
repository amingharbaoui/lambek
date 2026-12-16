function Get-LambekKnownFolder {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param()

    $system = Get-LambekSystemVocabulary
    if ($script:KnownFolderCache) { return $script:KnownFolderCache }

    # Folder names of the packs ("bureau", "telechargements"), then every special folder of this machine
    $folders = @{}
    foreach ($pack in $script:Packs.Values) {
        foreach ($name in $pack.Folders.Keys) { $folders[$name] = $pack.Folders[$name] }
    }

    # A system name made of small words ("send to") would catch ordinary sentences: it stays out
    $small = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($language in Get-LambekAvailableLanguage) {
        $small.UnionWith((Get-LambekLexicon -Language $language).StopWords)
        foreach ($pack in $script:Packs.Values) {
            if (-not $pack.Words.ContainsKey($language)) { continue }
            foreach ($word in $pack.Words[$language].Keys) {
                if (@($pack.Words[$language][$word]) -match '\^') { [void] $small.Add($word) }
            }
        }
    }
    $system = $system.Folders
    foreach ($name in $system.Keys) {
        if ($folders.ContainsKey($name)) { continue }
        if (@($name -split ' ' | Where-Object { $small.Contains($_) }).Count -gt 0) { continue }
        $folders[$name] = $system[$name]
    }

    $script:KnownFolderCache = $folders
    return $folders
}
