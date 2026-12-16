function Get-LambekSpeechMention {
    param([pscustomobject] $Clause, [string] $Gender, [hashtable] $Data)

    # The ways of saying a clause about one already named: as it is, then with "c'est", "il", "elle"
    $ways = [System.Collections.Generic.List[object]]::new()
    $ways.Add([pscustomobject]@{ Text = $Clause.Text; Again = $false })
    $subject = "$($Clause.Item.Written.Subject)"
    if (-not $subject -or -not $Clause.Text.StartsWith("$subject ", [System.StringComparison]::OrdinalIgnoreCase)) { return $ways.ToArray() }
    $rest = $Clause.Text.Substring($subject.Length + 1)
    foreach ($rule in @($Data['Again'])) {
        $match = [regex]::Match($rest, "$($rule['From'])")
        if (-not $match.Success) { continue }
        $text = $match.Result("$($rule['To'])")
        if ($rule['Pronoun']) {
            if (-not $Gender -or -not $Data['Pronouns'] -or -not $Data['Pronouns'][$Gender]) { continue }
            $text = $text.Replace('{p}', "$($Data['Pronouns'][$Gender])")
        }
        $ways.Add([pscustomobject]@{ Text = $text; Again = $true })
    }
    return $ways.ToArray()
}
