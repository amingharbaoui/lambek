function Get-LambekStepVerb {
    # The verb of the action of a step, as its pack says it ("supprimer", "delete"); nothing in a language its pack
    # has no words for
    param([pscustomobject] $Step, [string] $Language)

    $found = Get-LambekAction -Id $Step.Action
    $types = @(foreach ($word in $found.Action.Verbs) {
            if ($found.Pack.Words.ContainsKey($Language) -and $found.Pack.Words[$Language].ContainsKey($word)) { @($found.Pack.Words[$Language][$word]) -match '^s\b' }
        })
    return Get-LambekActionVerb -Action $found.Action -Language $Language -Types $types
}
