function Get-LambekNamingNoun {
    # The nouns of a language for a thing that bears a name ("fichier", "dossier", "map"), with what each one is (File,
    # Directory): the words of the parameters the packs mark so (Names), kept to those the packs know in this language
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [string] $Language
    )

    $nouns = @{}
    foreach ($pack in $script:Packs.Values) {
        if (-not $pack.Words.ContainsKey($Language)) { continue }
        foreach ($action in @($pack.Actions)) {
            foreach ($parameter in @($action.Parameters | Where-Object { $_['Names'] -and $_.ContainsKey('Words') })) {
                foreach ($word in $parameter.Words.Keys) { if ($pack.Words[$Language].ContainsKey($word)) { $nouns[$word] = $parameter.Words[$word] } }
            }
        }
    }
    return $nouns
}
