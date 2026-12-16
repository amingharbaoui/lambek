function Remove-LambekToldFact {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'The user asked for it in words: "forget that Rex is a dog".')]
    [CmdletBinding()]
    param(
        # The things told to forget, of this conversation or of the journal
        [Parameter(Mandatory)]
        [object[]] $Facts
    )

    # "forget that Rex is a dog": that thing told goes, from the conversation, the board and the journal, as if it had
    # never been told. Forgetting is the one thing that changes the journal: the line goes, and the lines after it are
    # chained again, each with the hash of the line now before it. What it had replaced, taken back already, goes with
    # it, so that nothing taken back counts again. It cannot be undone
    $hashes = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($fact in $Facts) {
        if ($fact.PSObject.Properties['Hash'] -and $fact.Hash) { [void] $hashes.Add("$($fact.Hash)") }
        if ($fact.PSObject.Properties['Replaces'] -and $fact.Replaces) { [void] $hashes.Add("$($fact.Replaces)") }
    }
    $told = Get-LambekTold
    $board = Get-LambekBoard
    for ($i = $told.Count - 1; $i -ge 0; $i--) {
        $one = $told[$i]
        $hash = $(if ($one.PSObject.Properties['Hash'] -and $one.Hash) { "$($one.Hash)" } else { '' })
        if (@($Facts | Where-Object { [object]::ReferenceEquals($_, $one) }).Count -gt 0 -or ($hash -and $hashes.Contains($hash))) {
            [void] $board.Take($one)
            $told.RemoveAt($i)
        }
    }
    Clear-LambekForgottenTrace -Facts $Facts -Hashes $hashes
    if ($hashes.Count -eq 0 -or -not (Test-Path -LiteralPath $script:ToldPath -PathType Leaf)) { return }
    # (each line kept is chained again; what names a line by its hash names it by its new one)
    # (a line that was not trusted, changed by hand, is left as it is, and stays untrusted: it is never chained)
    $renamed = @{}
    $previousHash = ''
    $trusted = ''
    $lines = [System.Collections.Generic.List[string]]::new()
    foreach ($line in Get-Content -LiteralPath $script:ToldPath -Encoding utf8) {
        if (-not $line.Trim()) { continue }
        try { $entry = $line | ConvertFrom-Json -AsHashtable } catch { $lines.Add($line); continue }
        $hash = "$($entry['Hash'])"
        $entry.Remove('Hash')
        if ("$($entry['PreviousHash'])" -ne $trusted -or (Get-LambekHash -Text ($entry | ConvertTo-Json -Compress -Depth 4)) -ne $hash) { $lines.Add($line); continue }
        $trusted = $hash
        if ($hashes.Contains($hash)) { continue }
        $entry['PreviousHash'] = $previousHash
        if ($entry.Contains('Replaces') -and $entry['Replaces'] -and $renamed.ContainsKey("$($entry['Replaces'])")) { $entry['Replaces'] = $renamed["$($entry['Replaces'])"] }
        $new = Get-LambekHash -Text ($entry | ConvertTo-Json -Compress -Depth 4)
        $renamed[$hash] = $new
        $entry.Hash = $new
        $previousHash = $new
        $lines.Add(($entry | ConvertTo-Json -Compress -Depth 4))
    }
    Set-Content -LiteralPath $script:ToldPath -Value $lines.ToArray() -Encoding utf8
    # (the things of this conversation carry the hash of their line: the new one)
    foreach ($one in $told) {
        if ($one.PSObject.Properties['Hash'] -and $one.Hash -and $renamed.ContainsKey("$($one.Hash)")) { $one.Hash = $renamed["$($one.Hash)"] }
        if ($one.PSObject.Properties['Replaces'] -and $one.Replaces -and $renamed.ContainsKey("$($one.Replaces)")) { $one.Replaces = $renamed["$($one.Replaces)"] }
    }
    # (the journal is read again from the disk, with what the board held from it)
    $script:ToldJournal = $null
}
