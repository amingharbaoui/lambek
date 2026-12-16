function Get-LambekSystemVocabulary {
    [CmdletBinding()]
    param()

    # Read again every ten minutes: a program installed or a folder added while Lambek runs is seen without a restart
    if ($script:SystemVocabulary -and ([datetime]::UtcNow - $script:SystemVocabulary.Read) -lt [timespan]::FromMinutes(10)) {
        return $script:SystemVocabulary
    }

    $script:SystemVocabulary = [pscustomobject]@{
        Folders = Get-LambekSystemFolder
        Kinds   = Get-LambekSystemKind
        Read    = [datetime]::UtcNow
    }
    $script:KnownFolderCache = $null
    $script:EntityRules = $null
    $script:KnownExtensions = $null
    return $script:SystemVocabulary
}
