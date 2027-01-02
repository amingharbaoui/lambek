function Test-LambekPackThing {
    # Whether a word is a thing a pack names in this language ("fichiers", "photos"), as written or by its base form
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [string] $Word,

        [Parameter(Mandatory)]
        [string] $Language
    )

    $base = @(ConvertTo-LambekBaseForm -Tokens @(ConvertTo-LambekNormalizedText -Text $Word) -Language $Language)[0]
    foreach ($pack in $script:Packs.Values) {
        if (-not $pack.Words.ContainsKey($Language)) { continue }
        if ($pack.Words[$Language].ContainsKey($base) -and @($pack.Words[$Language][$base]) -ccontains 'o') { return $true }
    }
    return $false
}
