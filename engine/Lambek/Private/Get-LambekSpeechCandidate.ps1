function Get-LambekSpeechCandidate {
    param([string] $Verdict, [pscustomobject] $Conclusion, [object[]] $Reasons, [string] $Language)

    # Every way of saying it: each frame, each way of joining the reasons, and each way of saying again the one the
    # answer is about once it is named
    $data = Get-LambekSpeechData -Language $Language
    $one = $Conclusion.Item.Individual
    $gender = $null
    if ($one -and $one.Key -ne 'speaker') {
        $genders = @(foreach ($reason in $Reasons) {
                # (only what one is says it: "Moby n'est pas un poisson" says nothing of Moby)
                if (-not $reason.Item.Individual -or $reason.Item.Individual.Key -ne $one.Key -or $reason.Item.Kind -ne 'is') { continue }
                foreach ($rule in @($data['Gender'])) { if ("$($reason.Item.Written.Predicate)" -match "$($rule[0])") { "$($rule[1])" } }
            })
        $genders = @($genders | Sort-Object -Unique)
        if ($genders.Count -eq 1) { $gender = $genders[0] }
    }
    $about = { param($clause) $one -and $one.Key -ne 'speaker' -and $clause.Item.Individual -and $clause.Item.Individual.Key -eq $one.Key }
    $conclusion = [pscustomobject]@{ Text = $Conclusion.Text; Item = $Conclusion.Item; Conclusion = $true }
    $reasons = @($Reasons | ForEach-Object { [pscustomobject]@{ Text = $_.Text; Item = $_.Item; Conclusion = $false } })
    foreach ($frame in @($data['Frames'])) {
        $order = $(if ($frame['Reasons'] -eq 'before') { @($reasons) + @($conclusion) } else { @($conclusion) + @($reasons) })
        # The ways of saying each clause, in the order they are said: the first one about the one named says the name
        $named = $false
        $choices = @(foreach ($clause in $order) {
                if ((& $about $clause) -and $named) { , @(Get-LambekSpeechMention -Clause $clause -Gender $gender -Data $data) }
                else { , @([pscustomobject]@{ Text = $clause.Text; Again = $false }) }
                if (& $about $clause) { $named = $true }
            })
        $join = $data['Joins'][$frame['Join']]
        foreach ($picked in Get-LambekSpeechProduct -Choices $choices) {
            $texts = @($picked | ForEach-Object { $_.Text })
            $again = @($picked | Where-Object { $_.Again }).Count
            $c = $(if ($frame['Reasons'] -eq 'before') { $texts[-1] } else { $texts[0] })
            $p = @($(if ($frame['Reasons'] -eq 'before') { $texts[0..($texts.Count - 2)] } else { $texts[1..($texts.Count - 1)] }))
            foreach ($last in @($join['Last'])) {
                $joined = $p[-1]
                if ($p.Count -gt 1) { $joined = ($p[0..($p.Count - 2)] -join "$($join['Between'])") + "$last" + $p[-1] }
                $text = "$($frame['Text'])".Replace('{V}', "$($data['Verdicts'][$Verdict])").Replace('{C}', $c).Replace('{P}', $joined)
                foreach ($rule in @($data['Elide'])) { $text = [regex]::Replace($text, "$($rule[0])", "$($rule[1])") }
                $text = $text.Substring(0, 1).ToUpperInvariant() + $text.Substring(1)
                # (how many times the name is said again where it could have been said shortly)
                $mentions = @($order | Where-Object { & $about $_ }).Count
                [pscustomobject]@{
                    Text    = $text
                    Frame   = "$($frame['Name'])"
                    First   = $frame['Reasons'] -ne 'before'
                    Repeats = [math]::Max(0, $mentions - 1 - $again)
                    Mentions = $mentions
                }
            }
        }
    }
}
