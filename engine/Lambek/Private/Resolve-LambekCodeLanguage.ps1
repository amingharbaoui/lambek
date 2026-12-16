function Resolve-LambekCodeLanguage {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Name
    )

    # "js", "Node", "C#" or "c sharp": the language it names, or nothing
    $wanted = $Name.Trim().ToLowerInvariant() -replace '^c[\s-]*sharp$', 'csharp'
    foreach ($language in Get-LambekCodeLanguage) {
        if ($wanted -eq $language.Name.ToLowerInvariant() -or $wanted -in $language.Aliases) {
            return $language
        }
    }
    return $null
}
