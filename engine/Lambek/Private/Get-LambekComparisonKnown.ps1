function Get-LambekComparisonKnown {
    param([string] $Language)

    # What was told, here and before, read as one compared with another
    $told = @((Get-LambekTold).ToArray())
    $here = @($told | Where-Object { $_.PSObject.Properties['Hash'] -and $_.Hash } | ForEach-Object { $_.Hash })
    $before = @((Get-LambekToldJournal).ToArray() | Where-Object { $_.Hash -notin $here })
    foreach ($fact in @($before) + @($told)) {
        if ("$($fact.Language)" -ne $Language -or -not $fact.Text) { continue }
        if ($fact.PSObject.Properties['Replaced'] -and $fact.Replaced) { continue }
        # (what was kept as a thing one is, or a rule about kinds, says no one is more than another)
        if ($fact.PSObject.Properties['Core'] -and "$($fact.Core)".StartsWith('category(')) { continue }
        # (one done on a day is read as it was kept, with its day: "hier" said on the day it was told)
        $dated = $(if ($fact.PSObject.Properties['Core']) { [regex]::Match("$($fact.Core)", '^date\((?<of>[^|()]+)\|(?<who>[^|()]+)\|(?<day>[^|()]+)\)') })
        if ($dated -and $dated.Success) {
            [pscustomobject]@{ Fact = $fact; Item = [pscustomobject]@{ Kind = 'dated'; Of = $dated.Groups['of'].Value; Who = [pscustomobject]@{ Key = $dated.Groups['who'].Value }; Day = $dated.Groups['day'].Value; Said = "$($fact.Text)"; Several = $false } }
            continue
        }
        foreach ($read in @(Read-LambekComparison -Sentence (("$($fact.Text)".Trim()) -replace '[.!;]+\s*$', '') -Language $Language -Told | Where-Object { $_ })) {
            # (a sentence of several kept once for each two: each read back as the two it was kept for)
            if ($read.Kind -ne 'compare') { continue }
            if ($fact.PSObject.Properties['Core'] -and "$($fact.Core)".StartsWith('compare(') -and "$($fact.Core)" -ne "$(Get-LambekComparisonForm -Item $read)|") { continue }
            [pscustomobject]@{ Fact = $fact; Item = $read }
        }
    }
}
