function Get-LambekOnlyIf {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Asked,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $Facts,

        [Parameter(Mandatory)]
        [string] $Language,

        [string] $Register = 'vous'
    )

    # Nothing held answers the question, but a rule told would if its condition held: "s'il pleut, je prends le bus"
    # answers "est-ce que je prends le bus ?" only if it rains. It is said so, with the rule, and what was not told
    $rules = @($Facts | Where-Object { $_.PSObject.Properties['Condition'] -and $_.Condition })
    if ($rules.Count -eq 0) { return $null }
    $held = @($Facts | Where-Object { -not ($_.PSObject.Properties['Condition'] -and $_.Condition) })
    $supposed = foreach ($rule in $rules) {
        $then = $rule.PSObject.Copy()
        foreach ($name in 'Condition', 'Then', 'ThenForm', 'Hash', 'PreviousHash', 'ReasonFor') { $then.PSObject.Properties.Remove($name) }
        $then | Add-Member -NotePropertyName Core -NotePropertyValue "$($rule.Then)" -Force
        $then | Add-Member -NotePropertyName Form -NotePropertyValue "$($rule.ThenForm)" -Force
        $then | Add-Member -NotePropertyName Deduced -NotePropertyValue $true -Force
        $then | Add-Member -NotePropertyName Basis -NotePropertyValue @($rule) -Force
        $then | Add-Member -NotePropertyName Supposed -NotePropertyValue $true -Force
        $then
    }
    $supposed = @($supposed)
    $answers = @(Find-LambekTold -Asked $Asked -Facts (@($held) + $supposed) | Where-Object { $supposed -contains $_.Fact })
    if ($answers.Count -eq 0) { return $null }
    $lexicon = Get-LambekLexicon -Language $Language
    $say = $lexicon.Dialogue.Say
    $general = $lexicon.Dialogue['General']
    $lines = [System.Collections.Generic.List[string]]::new()
    $used = [System.Collections.Generic.List[object]]::new()
    foreach ($answer in $answers) {
        $rule = @($answer.Fact.Basis)[0]
        if ($used.Contains($rule)) { continue }
        $used.Add($rule)
        $if = Get-LambekFactSentence -Fact $rule.Condition -Register $Register
        $then = Get-LambekFactSentence -Fact $rule -Register $Register
        if ($if) { $if = Format-LambekInline -Text $if -Language $Language } else { $if = $say['Quote'] -f "$($rule.Condition.Text)".Trim() }
        # (a rule that cannot be said back is quoted as it was told)
        if ($if -and $then -and $say['OnlyIf']) { $line = $say['OnlyIf'] -f (Format-LambekFact -Fact $rule -Language $Language -Register $Register), $if }
        else { $line = $say['OnlyIfQuoted'] -f ($say['IfThen'] -f "$($rule.Condition.Text)".Trim(), "$($rule.Text)".Trim()), $if }
        if ($general -and $general['Elide']) { foreach ($pair in $general['Elide'].GetEnumerator()) { $line = [regex]::Replace($line, "(?<!\p{L})$([regex]::Escape($pair.Key))(?!\p{L})", $pair.Value) } }
        $lines.Add($line)
    }
    Set-LambekLastProof -Facts $used.ToArray()
    return ($lines -join "`n")
}
