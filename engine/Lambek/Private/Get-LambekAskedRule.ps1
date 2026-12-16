function Get-LambekAskedRule {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Asked
    )

    # The meaning of a question is the body of a rule: "where does my sister live" is
    #   answer(E) :- event(E, "verb:live"), agent(E, "my sister"), says(E, "place").
    # Every event that satisfies it is an answer, with the proof of why
    # (everything told: the rules told too, but nothing deduced)
    if ($Asked.All) { return 'answer(E) :- event(E, V), not deduced(E).' }
    $rules = foreach ($action in @($Asked.Actions)) {
        $body = [System.Collections.Generic.List[string]]::new()
        # "qu'est-ce que je fais", "what do I do": "do" stands for any verb that is done (not "be", not "have")
        $doing = $Asked.PSObject.Properties['Doing'] -and $Asked.Doing
        if ($doing) { $body.Add('event(E, V)'); $body.Add('not rule(E)'); $body.Add('not static(V)') }
        else { $body.Add("event(E, $(ConvertTo-LambekTerm -Value $action))") }
        # "what is my name": the other side of "my name is Amin", whichever side it was told on, and whichever
        # side the grammar took "my name" for
        $side = $null
        if ($Asked.PSObject.Properties['Either'] -and $Asked.Either) {
            if ($Asked.Wanted -eq 'agent' -and $Asked.Parameters.Contains('object')) { $side = $Asked.Parameters['object'] }
            elseif ($Asked.Wanted -eq 'object' -and $Asked.Name -and $Asked.Parameters.Count -eq 0) { $side = $Asked.Name }
        }
        if ($side) {
            $body.Add("about(E, $(ConvertTo-LambekTerm -Value $side))")
        }
        else {
            if ($Asked.PSObject.Properties['Name'] -and $Asked.Name) { $body.Add("agent(E, $(ConvertTo-LambekTerm -Value $Asked.Name))") }
            elseif ($Asked.Person) { $body.Add("by(E, ""$($Asked.Person)"")") }
            if (-not $doing -and $Asked.PSObject.Properties['Wanted'] -and $Asked.Wanted -in 'object', 'place') { $body.Add("says(E, ""$($Asked.Wanted)"")") }
            foreach ($name in $Asked.Parameters.Keys) { $body.Add("holds(E, $(ConvertTo-LambekTerm -Value $name), $(ConvertTo-LambekTerm -Value $Asked.Parameters[$name]))") }
        }
        # The same words of time mean the same day only when they were said the same day
        if ($Asked.Time) { $body.Add("on(E, ""$($Asked.Day)"")") }
        # "what do I like" asks for what is so; "do I like coffee" may be answered by a "no" told as well
        if (-not ($Asked.PSObject.Properties['Wanted'] -and $Asked.Wanted -in 'whether', 'reason')) { $body.Add('not negated(E)') }
        "answer(E) :- $($body -join ', ')."
    }
    return (@($rules) -join "`n")
}
