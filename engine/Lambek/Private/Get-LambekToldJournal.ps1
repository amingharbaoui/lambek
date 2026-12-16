function Get-LambekToldJournal {
    # What was told in every conversation, oldest first, read once. A line whose hash is not the one of its content,
    # or that does not follow the last line trusted, was changed by hand: it is left out, and the answer says so
    if ($null -ne $script:ToldJournal) { return , $script:ToldJournal }
    $script:ToldJournal = [System.Collections.Generic.List[object]]::new()
    $script:ToldDoubt = 0
    # What the board held from the journal is read again with it
    (Get-LambekBoard).Drop('journal')
    if (-not (Test-Path -LiteralPath $script:ToldPath -PathType Leaf)) { return , $script:ToldJournal }
    $previousHash = ''
    foreach ($line in Get-Content -LiteralPath $script:ToldPath -Encoding utf8) {
        if (-not $line.Trim()) { continue }
        try { $entry = $line | ConvertFrom-Json -AsHashtable } catch { $script:ToldDoubt++; continue }
        $hash = "$($entry['Hash'])"
        $entry.Remove('Hash')
        if ("$($entry['PreviousHash'])" -ne $previousHash -or (Get-LambekHash -Text ($entry | ConvertTo-Json -Compress -Depth 4)) -ne $hash) {
            $script:ToldDoubt++
            continue
        }
        $entry.Hash = $hash
        $previousHash = $hash
        $fact = [pscustomobject] $entry
        # (a rule keeps its condition as a thing of its own)
        if ($entry.Contains('Condition') -and $entry['Condition']) { $fact.Condition = [pscustomobject] $entry['Condition'] }
        $script:ToldJournal.Add($fact)
        # (a line written before the board has no status: it was told)
        $status = 'told'
        if ($entry.Contains('Status') -and $entry['Status']) { $status = "$($entry['Status'])" }
        # (a line that replaces another is a thing told like any other: what it replaces is said by its own field)
        if ($status -eq 'replaces') { $status = 'told' }
        [void] (Add-LambekBoardFact -Fact $fact -Status $status -Source 'journal')
    }
    # A line a later line replaces is left where it is and no longer counts (Set-LambekToldReplaced)
    $replaced = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($fact in $script:ToldJournal) {
        if ($fact.PSObject.Properties['Replaces'] -and $fact.Replaces) { [void] $replaced.Add("$($fact.Replaces)") }
    }
    foreach ($fact in $script:ToldJournal) {
        if ($replaced.Contains("$($fact.Hash)")) { $fact | Add-Member -NotePropertyName Replaced -NotePropertyValue $true -Force }
    }
    return , $script:ToldJournal
}
