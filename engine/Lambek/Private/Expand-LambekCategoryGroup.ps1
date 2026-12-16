function Expand-LambekCategoryGroup {
    param([object[]] $Sentences, [string] $Language)

    # "Rex et Max sont des chiens. Ils aboient.": "ils", "they", "sie" stand for the ones told of together last, here
    # or before; what is told of them is told of each ("Rex et Max aboient", split as any two told together), what is
    # asked of them is asked of each ("Rex aboie-t-il ?", "Max aboie-t-il ?"), marked Each. A question of two named at
    # once ("Rex et Max aboient-ils ?", "do Rex and Max bark?") that does not read whole is asked of each the same way.
    # A pronoun whose gender says none of the group ("elles" of what was said "des chiens"), or with no group told,
    # stands for no one
    $joins = @(Get-LambekConjunctionWord -Language $Language)
    if ($joins.Count -eq 0) { return $Sentences }
    $pattern = "(?i)^(?:$(@($joins | ForEach-Object { [regex]::Escape("$_") }) -join '|'))$"
    # (the word that joined them, as it was said: "et", not "mais")
    $joinOf = { param($text) $said = @("$text" -split '\s+' | Where-Object { $_ -match $pattern }); $(if ($said.Count -gt 0) { $said[0] } else { $joins[0] }) }
    # (the group told last before the message: the things told together last, read again)
    $group = $null
    $known = @(Get-LambekCategoryKnown -Language $Language | Where-Object { $_.Fact.PSObject.Properties['Group'] -and $_.Fact.Group })
    if ($known.Count -gt 0) {
        $last = "$($known[-1].Fact.Group)"
        $group = Get-LambekCategoryGroupOf -Read @($known | Where-Object { "$($_.Fact.Group)" -eq $last } | ForEach-Object { $_.Item }) -Language $Language
        if ($group) { $group | Add-Member -NotePropertyName Join -NotePropertyValue (& $joinOf $last) }
    }
    $out = [System.Collections.Generic.List[object]]::new()
    for ($s = 0; $s -lt $Sentences.Count; $s++) {
        $sentence = $Sentences[$s]
        # (a group told here: the sentences split from one sentence, one after the other)
        if ($sentence.PSObject.Properties['Group'] -and $sentence.Group -and -not $sentence.Question) {
            $together = @($Sentences | Where-Object { $_.PSObject.Properties['Group'] -and "$($_.Group)" -eq "$($sentence.Group)" })
            if ([object]::ReferenceEquals($together[0], $sentence)) {
                $read = @($together | ForEach-Object { Read-LambekCategorySentence -Sentence $_.Text -Language $Language })
                $here = Get-LambekCategoryGroupOf -Read $read -Language $Language
                if ($here) { $here | Add-Member -NotePropertyName Join -NotePropertyValue (& $joinOf $sentence.Group); $group = $here }
            }
            $out.Add($sentence)
            continue
        }
        $words = @($sentence.Text.Trim() -split '\s+' | Where-Object { $_ })
        $pronoun = Get-LambekCategoryGroupPronoun -Words $words -Language $Language
        $asked = @()
        $names = @()
        $keys = @()
        $together = ''
        if ($pronoun -and $group) {
            $genders = @($group.Genders)
            $fits = -not (($pronoun.Gender -eq 'Fem' -and 'Masc' -in $genders) -or ($pronoun.Gender -eq 'Masc' -and $genders.Count -eq 1 -and $genders[0] -eq 'Fem'))
            if ($fits) {
                if (-not $sentence.Question) {
                    # (told of the group: the group in the pronoun's place, then split as any two told together)
                    if ($pronoun.Joined -or $pronoun.Elided) { $out.Add($sentence); continue }
                    $names = @($group.Members | ForEach-Object { "$($_.Written)" })
                    $both = (@($names | Select-Object -SkipLast 1) -join ', ') + " $($group.Join) $($names[-1])"
                    $text = @(for ($i = 0; $i -lt $words.Count; $i++) { if ($i -eq $pronoun.At) { $both } else { $words[$i] } }) -join ' '
                    $text = $text.Substring(0, 1).ToUpperInvariant() + $text.Substring(1)
                    $split = @(Split-LambekCategorySentence -Text "$text." -Language $Language)
                    $parts = @(Split-LambekCategoryCoordination -Sentences $split -Language $Language)
                    if ($parts.Count -ge 2 -and @($parts | Where-Object { $_.PSObject.Properties['Group'] }).Count -eq $parts.Count) {
                        foreach ($part in $parts) { $out.Add($part) }
                        continue
                    }
                    $out.Add($sentence)
                    continue
                }
                # (asked of each: in the pronoun's place, or before the word it is joined to, "Rex aboient-ils")
                $names = @($group.Members | ForEach-Object { "$($_.Written)" })
                $keys = @($group.Members | ForEach-Object { "$($_.Key)" })
                $together = (@($names | Select-Object -SkipLast 1) -join ', ') + " $($group.Join) $($names[-1])"
                $asked = @(foreach ($member in $group.Members) {
                        $one = @(for ($i = 0; $i -lt $words.Count; $i++) { if ($i -eq $pronoun.At -and -not $pronoun.Joined) { "$($pronoun.Elided)$($member.Written)" } else { $words[$i] } })
                        if ($pronoun.Joined) { $one[0] = $one[0].Substring(0, 1).ToLowerInvariant() + $one[0].Substring(1); $one = @("$($member.Written)") + $one }
                        , $one
                    })
            }
        }
        elseif ($sentence.Question) {
            # (two named, joined: "Rex et Max", "Rex and Max", even where the whole reads some other way, "bellen Rex
            # und Max" as barking at Max; each part asked alone must be about the one named)
            $at = @(for ($i = 1; $i -lt $words.Count - 1; $i++) { if ($words[$i] -match $pattern -and $words[$i - 1] -cmatch '^\p{Lu}\p{L}*$' -and $words[$i + 1] -cmatch '^\p{Lu}\p{L}*$') { $i } })
            if ($at.Count -eq 1) {
                $i = $at[0]
                $asked = @(
                    , @(for ($k = 0; $k -lt $words.Count; $k++) { if ($k -ne $i -and $k -ne $i + 1) { $words[$k] } })
                    , @(for ($k = 0; $k -lt $words.Count; $k++) { if ($k -ne $i - 1 -and $k -ne $i) { $words[$k] } })
                )
                $names = @($words[$i - 1], $words[$i + 1])
                $together = "$($words[$i - 1]) $($words[$i]) $($words[$i + 1])"
                $keys = @(foreach ($k in ($i - 1), ($i + 1)) { $who = ConvertTo-LambekCategoryIndividual -Text $words[$k] -Language $Language; if ($who -and "$($who.Key)" -like 'name:*') { "$($who.Key)" } else { '-' } })
            }
        }
        if ($asked.Count -ge 2) {
            # (the first word with a capital only because it opens the question is written small, "do Rex bark": never
            # the name itself)
            $asked = @(for ($k = 0; $k -lt $asked.Count; $k++) {
                    $one = @($asked[$k])
                    if ($one[0] -cne $names[$k] -and $one[0] -cmatch '^\p{Lu}') { $one[0] = $one[0].Substring(0, 1).ToLowerInvariant() + $one[0].Substring(1) }
                    $one -join ' '
                })
            # (each read alone, about the one it is asked of)
            $about = @(for ($k = 0; $k -lt $asked.Count; $k++) {
                    $read = Read-LambekCategorySentence -Sentence $asked[$k] -Language $Language -Question
                    if ($read -and $read.PSObject.Properties['Individual'] -and $read.Individual -and "$($read.Individual.Key)" -eq $keys[$k]) { $k }
                })
            if ($about.Count -eq $asked.Count) {
                foreach ($k in 0..($asked.Count - 1)) { $out.Add([pscustomobject]@{ Original = "$($asked[$k]) ?"; Text = $asked[$k]; Question = $true; Correcting = $false; Each = $true; Member = $names[$k]; Together = $together }) }
                continue
            }
        }
        # (a question opened by a capital only because it opens it, "Ladra Rex?", or a sentence that names nobody in a
        # language that leaves the one it is about out, "ladra?", "abbaiano?")
        if (-not $pronoun) {
            $alone = @(Expand-LambekCategoryDropped -Sentence $sentence -Words $words -Group $group -Before @($out) -Language $Language)
            if ($alone.Count -gt 0) { foreach ($one in $alone) { $out.Add($one) }; continue }
        }
        $out.Add($sentence)
    }
    return @($out)
}
