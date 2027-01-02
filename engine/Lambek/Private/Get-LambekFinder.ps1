function Get-LambekFinder {
    # How a language asks to look for files, from the words of the packs: the action that finds files by a part of their
    # name, a verb that gives its order, and the noun for a file. Nothing when the packs have no such words in it
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Language
    )

    $nouns = Get-LambekNamingNoun -Language $Language
    $file = @($nouns.Keys | Where-Object { $nouns[$_] -eq 'File' } | Sort-Object) | Select-Object -First 1
    if (-not $file) { return $null }
    $asking = @((Get-LambekLexicon -Language $Language).Interrogatives)
    foreach ($pack in $script:Packs.Values) {
        if (-not $pack.Words.ContainsKey($Language)) { continue }
        foreach ($action in @($pack.Actions | Where-Object { @($_.Parameters | Where-Object { $_['Loose'] -eq 'part' }).Count -gt 0 })) {
            $verbs = @($action.Verbs | Where-Object { $pack.Words[$Language].ContainsKey($_) -and @($pack.Words[$Language][$_]) -ccontains 's o^l' -and $_ -notin $asking })
            if ($verbs.Count -gt 0) { return [pscustomobject]@{ Action = $action.Id; Verbs = $verbs; Noun = $file } }
        }
    }
    return $null
}
