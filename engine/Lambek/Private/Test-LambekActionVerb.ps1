function Test-LambekActionVerb {
    param([string] $Word)

    # A word that is the verb of some action of a pack
    foreach ($pack in $script:Packs.Values) {
        foreach ($action in $pack.Actions) { if ($Word -in $action.Verbs) { return $true } }
    }
    return $false
}
