function Get-LambekCategoryCount {
    param([object[]] $Readings, [int] $At, [string] $Language, [string[]] $Surface)

    # How many is said from a word on, with the words learned to say it before a number (Dialogue.General.Counting:
    # AtLeast, AtMost, Exactly, where English says "at least", "at most", "exactly"), then the number (a NUM the
    # language writes, or figures; "un" too, read as an article), then a noun or an adjective: {Least; Most; Next, the word after the number}. The
    # words as written (Surface: the written word at the first reading of each, nothing at the others: "au" is read
    # "a le"); without them, the readings
    $dialogue = (Get-LambekLexicon -Language $Language).Dialogue
    $general = $(if ($dialogue -and $dialogue['General']) { $dialogue['General'] } else { $null })
    if (-not $general -or -not $general.Contains('Counting')) { return $null }
    if (-not $Surface) { $Surface = [string[]] @($Readings | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$($_.Form)" }) }
    if ($At -ge $Surface.Count -or -not $Surface[$At]) { return $null }
    $after = { param([int] $p) $p++; while ($p -lt $Surface.Count -and -not $Surface[$p]) { $p++ }; $p }
    $numbers = (Get-LambekLexicon -Language $Language).Numbers
    foreach ($way in 'AtLeast', 'AtMost', 'Exactly') {
        foreach ($phrase in @($general['Counting'][$way])) {
            $words = @((ConvertTo-LambekNormalizedText -Text "$phrase") -split ' ' | Where-Object { $_ })
            if ($words.Count -eq 0) { continue }
            $p = $At
            $same = $true
            foreach ($word in $words) {
                if ($p -ge $Surface.Count -or $Surface[$p] -ne $word) { $same = $false; break }
                $p = & $after $p
            }
            if (-not $same -or $p + 1 -ge $Readings.Count) { continue }
            $said = "$($Readings[$p].Form)"
            $value = $null
            if ($said -match '^\d+$') { $value = [long] $said }
            elseif ("$($Readings[$p].Upos)" -in 'NUM', 'DET' -and $numbers) {
                # (as the dictionary writes it, with its accents or without: "tres" of "tres")
                foreach ($spelled in @($said.ToLowerInvariant(), (ConvertTo-LambekNormalizedText -Text $said))) {
                    if ($numbers.ContainsKey($spelled) -and "$($numbers[$spelled])" -match '^\d+$') { $value = [long] "$($numbers[$spelled])"; break }
                }
            }
            if ($null -eq $value -or "$($Readings[$p + 1].Upos)" -notin 'NOUN', 'ADJ') { continue }
            return [pscustomobject]@{
                Least = $(if ($way -ne 'AtMost') { $value } else { $null })
                Most = $(if ($way -ne 'AtLeast') { $value } else { $null })
                Start = $At
                Next = $p + 1
            }
        }
    }
    return $null
}
