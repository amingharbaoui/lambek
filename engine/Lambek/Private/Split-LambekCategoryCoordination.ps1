function Split-LambekCategoryCoordination {
    param([object[]] $Sentences, [string] $Language)

    # (only the words that say both, "et", "and", "und", learned where English says "and" or "but": never "ou", "o",
    # "oder", which say one of them)
    $joins = @(Get-LambekConjunctionWord -Language $Language | ForEach-Object { [regex]::Escape("$_") })
    foreach ($sentence in $Sentences) {
        # A sentence that says not of two things ("Rex n'est ni un chat ni un oiseau"): two sentences that each say
        # not, said back as it was said, once
        if (-not $sentence.Question) {
            $neither = @(Split-LambekCategoryNeither -Text $sentence.Text -Language $Language)
            if ($neither.Count -eq 2) {
                $split = @(Split-LambekCategorySentence -Text (($neither | ForEach-Object { "$_." }) -join ' ') -Language $Language)
                if ($split.Count -eq 2) {
                    foreach ($part in $split) { $part | Add-Member -NotePropertyName Joined -NotePropertyValue $sentence.Original -Force }
                    $split
                    continue
                }
            }
        }
        # A sentence told with two kinds or two things said of the same ("tous les chats et les chiens sont des
        # animaux", "tous les chats sont noirs et gentils", "tous les chiens aboient et mordent"): two sentences
        if (-not $sentence.Question -and $joins.Count -gt 0) {
            $both = @(Split-LambekCategoryBoth -Text $sentence.Text -Language $Language -Joins $joins)
            if ($both.Count -eq 2) {
                $split = @(Split-LambekCategorySentence -Text (($both | ForEach-Object { "$_." }) -join ' ') -Language $Language)
                if ($split.Count -eq 2) { $split; continue }
            }
        }
        # (only a sentence told, with a word that joins, that does not read as it is, its shape aside)
        if ($sentence.Question -or $joins.Count -eq 0 -or $sentence.Text -notmatch "(?i)(^|\s)($($joins -join '|'))(\s|$)" -or
            (Read-LambekCategorySentence -Sentence $sentence.Text -Language $Language)) { $sentence; continue }
        # (names said together are names in each part too: "Mimi" of "Lola e Mimi sono mucche" is no plural of "mimo"
        # in "Mimi sono mucche")
        # (kept for the rest of the message, whose facts are read again from these parts)
        $script:JoinedNames = @(@(if ((Test-Path -Path 'variable:script:JoinedNames') -and $script:JoinedNames) { $script:JoinedNames }) + @(Get-LambekJoinedName -Text $sentence.Text -Language $Language) | Select-Object -Unique)
        [string[]] $parts = Split-LambekCoordination -Text $sentence.Original -Language $Language
        # (two named, joined, which the reader of plain sentences does not split, "Rex e Max non abbaiano": each name
        # with what follows them, as it was said, when the reader here reads each part about that name)
        if ($parts.Count -le 1) {
            $named = [regex]::Match($sentence.Text, "^(?<one>\p{Lu}\p{L}*)\s+(?:$($joins -join '|'))\s+(?<two>\p{Lu}\p{L}*)\s+(?<rest>\S.*)$")
            if ($named.Success) {
                $each = @(foreach ($who in $named.Groups['one'].Value, $named.Groups['two'].Value) {
                        # (said of one, the verb in the singular when that reads too: "Rex non abbaia")
                        $rest = $named.Groups['rest'].Value
                        $key = ConvertTo-LambekCategoryIndividual -Text $who -Language $Language
                        $found = $null
                        foreach ($text in @("$who $(Get-LambekSingular -Text $rest -Language $Language -Before $who)", "$who $rest")) {
                            $one = Read-LambekCategorySentence -Sentence $text -Language $Language
                            if ($one -and $key -and $one.PSObject.Properties['Individual'] -and $one.Individual -and "$($one.Individual.Key)" -eq "$($key.Key)") { $found = $text; break }
                        }
                        if ($found) { $found }
                    })
                if ($each.Count -eq 2) { [string[]] $parts = $each }
            }
        }
        $split = @()
        if ($parts.Count -gt 1) { $split = @(Split-LambekCategorySentence -Text (($parts | ForEach-Object { "$_." }) -join ' ') -Language $Language) }
        $read = @($split | Where-Object { -not $_.Question -and (Read-LambekCategorySentence -Sentence $_.Text -Language $Language -Shape) })
        if ($parts.Count -gt 1 -and $split.Count -eq $parts.Count -and $read.Count -eq $split.Count) {
            # (what they are said to be together is said back as it was said, once: "Rex et Max sont des chiens", not "Rex
            # est des chiens"; what they do is said of each, "your sister lives in Lyon")
            $kinds = @($split | ForEach-Object { (Read-LambekCategorySentence -Sentence $_.Text -Language $Language -Shape).Kind })
            if (@($kinds | Where-Object { $_ -notin 'is', 'isnot' }).Count -eq 0) {
                foreach ($part in $split) { $part | Add-Member -NotePropertyName Joined -NotePropertyValue $sentence.Original -Force }
            }
            # (the ones told of together, which "ils" or "they" may stand for after: Expand-LambekCategoryGroup)
            foreach ($part in $split) { $part | Add-Member -NotePropertyName Group -NotePropertyValue $sentence.Original -Force }
            $split
        }
        else { $sentence }
    }
}
