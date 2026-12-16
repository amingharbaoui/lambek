function Format-LambekLiteralStep {
    param([pscustomobject] $Step, [hashtable] $Action, [string] $Language, [hashtable] $Units)

    # The plan as it is: the title of the action, then each value by name
    $title = $Step.Action
    if ($Action.ContainsKey('Title') -and $Action.Title.ContainsKey($Language)) { $title = $Action.Title[$Language] }
    $pairs = foreach ($name in $Step.Parameters.Keys) {
        "$name = $(Format-LambekHumanValue -Name $name -Value (Add-LambekQuote -Value $Step.Parameters[$name] -Units $Units) -Units $Units)"
    }
    return "$($title.ToLowerInvariant()) ($($pairs -join ', '))"
}
