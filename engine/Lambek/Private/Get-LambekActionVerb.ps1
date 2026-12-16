function Get-LambekActionVerb {
    param(
        [hashtable] $Action,
        [string] $Language,
        [string[]] $Types
    )

    # The verb of the action in this language, when one of its types is a solution, as the action says it, with its accents
    $pack = (Get-LambekAction -Id $Action.Id).Pack
    if (-not $pack.Words.ContainsKey($Language)) { return $null }
    foreach ($verb in $Action.Verbs) {
        if (-not $pack.Words[$Language].ContainsKey($verb)) { continue }
        if (@($pack.Words[$Language][$verb] | Where-Object { $_ -in $Types }).Count -eq 0) { continue }
        if ($Action.ContainsKey('Say') -and $Action.Say.ContainsKey($Language)) {
            $said = (@($Action.Say[$Language])[0] -split ' ')[0]
            if ((ConvertTo-LambekNormalizedText -Text $said) -eq $verb) { return $said }
        }
        return $verb
    }
    return $null
}
