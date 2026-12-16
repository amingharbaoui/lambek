function Get-LambekToldLogic {
    [CmdletBinding()]
    param(
        # The things told, each one an event of the logic: e0, e1, ...
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $Facts
    )

    # Everything told, as facts of the logic (an event, who, what goes with it, when), with the rules
    # that say what follows from them and the words each language has for "be" and "in"
    $logic = [LambekLogic]::new()
    if ($null -eq $script:KnowledgeRules) {
        $script:KnowledgeRules = ConvertFrom-LambekLogic -Text (Get-Content -LiteralPath (Join-Path $PSScriptRoot '../Data/knowledge.dl') -Raw)
    }
    foreach ($clause in $script:KnowledgeRules) { $logic.Rules.Add($clause) }
    foreach ($language in Get-LambekAvailableLanguage) {
        $dialogue = (Get-LambekLexicon -Language $language).Dialogue
        if (-not $dialogue -or -not $dialogue['General'] -or -not $dialogue['General']['Logic']) { continue }
        foreach ($name in $dialogue['General']['Logic'].Keys) {
            foreach ($word in @($dialogue['General']['Logic'][$name])) { [void] $logic.Add($name, [string[]] @("$word")) }
        }
    }
    $plain = { param($value) (ConvertTo-LambekNormalizedText -Text (Format-LambekValue -Value $value)).Trim() }
    for ($i = 0; $i -lt $Facts.Count; $i++) {
        $fact = $Facts[$i]
        $id = "e$i"
        # A rule told is an event of its own: what it says holds only through the things deduced from it
        if ($fact.PSObject.Properties['Condition'] -and $fact.Condition) {
            [void] $logic.Add('event', [string[]] @($id, 'if'))
            [void] $logic.Add('rule', [string[]] @($id))
            continue
        }
        if ($fact.PSObject.Properties['Deduced'] -and $fact.Deduced) { [void] $logic.Add('deduced', [string[]] @($id)) }
        [void] $logic.Add('event', [string[]] @($id, (& $plain $fact.Action)))
        $who = 'speaker'
        if ($fact.Agent -ne 'speaker') { $who = & $plain $fact.Name; if (-not $who) { $who = 'other' } }
        [void] $logic.Add('agent', [string[]] @($id, $who))
        # A thing read back from the journal carries its values as text; one of this conversation, as they were read
        if ($fact.PSObject.Properties['Values']) { $roles = $fact.Values } else { $roles = $fact.Parameters }
        foreach ($name in @($roles.Keys)) { [void] $logic.Add('role', [string[]] @($id, (& $plain $name), (& $plain $roles[$name]))) }
        if ($fact.Day) { [void] $logic.Add('on', [string[]] @($id, "$($fact.Day)")) }
        if ($fact.PSObject.Properties['Negated'] -and $fact.Negated) { [void] $logic.Add('negated', [string[]] @($id)) }
    }
    # "A because B": because(A, B), between the events that carry them
    for ($i = 0; $i -lt $Facts.Count; $i++) {
        if (-not $Facts[$i].PSObject.Properties['ReasonFor'] -or -not $Facts[$i].ReasonFor) { continue }
        for ($j = 0; $j -lt $Facts.Count; $j++) {
            if ($Facts[$j].PSObject.Properties['Core'] -and $Facts[$j].Core -and
                [LambekBoard]::Canonical("$($Facts[$j].Core)") -ceq [LambekBoard]::Canonical("$($Facts[$i].ReasonFor)")) { [void] $logic.Add('because', [string[]] @("e$j", "e$i")) }
        }
    }
    return $logic
}
