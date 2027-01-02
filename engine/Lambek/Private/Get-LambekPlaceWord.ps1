function Get-LambekPlaceWord {
    # The words a language puts before a place ("in", "dans", "op", "vers"): those the packs give their parameters that
    # take a path, kept to the words they know in this language
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [string] $Language
    )

    return @(foreach ($pack in $script:Packs.Values) {
            if (-not $pack.Words.ContainsKey($Language)) { continue }
            foreach ($action in @($pack.Actions)) {
                foreach ($parameter in @($action.Parameters | Where-Object { $_.ContainsKey('After') -and $_.ContainsKey('Entities') -and 'path' -in @($_.Entities) })) {
                    foreach ($word in @($parameter.After)) { if ($pack.Words[$Language].ContainsKey($word)) { $word } }
                }
            }
        }) | Select-Object -Unique
}
