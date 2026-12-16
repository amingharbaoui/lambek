function Get-LambekTimeWord {
    param([string] $Language)

    # The words of a language that put one thing done before or after another (Dialogue.General.Time: "avant",
    # "apres", "vor", "nach"), and those of the days counted from today (Dialogue.Times, "day" only: "hier", "gestern"),
    # each as its words; nothing when it has none
    if ($null -eq $script:TimeWords) { $script:TimeWords = @{} }
    if ($script:TimeWords.ContainsKey($Language)) { return $script:TimeWords[$Language] }
    $dialogue = (Get-LambekLexicon -Language $Language).Dialogue
    $general = $(if ($dialogue -and $dialogue['General']) { $dialogue['General'] } else { $null })
    # (each run of words written as one string, its words apart by one space)
    $runs = { param($list) @(@($list) | Where-Object { $_ } | ForEach-Object { (@((ConvertTo-LambekNormalizedText -Text ("$_" -replace "['\u2019]", "' ")) -split '\s+' | Where-Object { $_ }) -join ' ') }) }
    $time = $(if ($general -and $general.Contains('Time')) { $general['Time'] } else { $null })
    $days = [System.Collections.Generic.List[object]]::new()
    if ($dialogue -and $dialogue['Times'] -is [System.Collections.IDictionary]) {
        foreach ($phrase in @($dialogue['Times'].Keys)) {
            $unit, $offset = "$($dialogue['Times'][$phrase])" -split ':'
            if ($unit -ne 'day') { continue }
            $days.Add([pscustomobject]@{ Words = (@((ConvertTo-LambekNormalizedText -Text ("$phrase" -replace "['\u2019]", "' ")) -split '\s+' | Where-Object { $_ }) -join ' '); Offset = [int] $offset })
        }
    }
    $words = $null
    if ($time -or $days.Count -gt 0) {
        $words = [pscustomobject]@{
            Before = $(if ($time) { @(& $runs $time['Before']) } else { @() })
            After  = $(if ($time) { @(& $runs $time['After']) } else { @() })
            Days   = @($days | Sort-Object { - @($_.Words -split ' ').Count })
        }
    }
    $script:TimeWords[$Language] = $words
    return $words
}
