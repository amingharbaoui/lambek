function Read-LambekExistQuestion {
    param([string[]] $Tokens, [object[]] $Exists, $General)

    # "combien y a-t-il de chats ?", "how many cats are there?": the words that ask how many, the words that say it is
    # there in any order, and one thing; nothing else
    $how = Find-LambekPhrase -Tokens $Tokens -Phrases @($General['HowMany'])
    if (-not $how) { return $null }
    $left = [System.Collections.Generic.List[string]]::new()
    for ($i = 0; $i -lt $Tokens.Count; $i++) { if ($i -lt $how.At -or $i -ge $how.At + $how.Length) { $left.Add($Tokens[$i]) } }
    foreach ($exist in @($Exists | Sort-Object { -$_.Count })) {
        $rest = [System.Collections.Generic.List[string]]::new($left)
        $all = $true
        foreach ($word in $exist) { if (-not $rest.Remove($word)) { $all = $false; break } }
        if (-not $all) { continue }
        # (what links the number to the thing, "de chats", and the letters a verb puts before its subject, "a-t-il")
        $things = @($rest | Where-Object { $_ -notin @($General['CountOf']) -and $_.Length -gt 1 })
        if ($things.Count -ne 1) { continue }
        return $things[0]
    }
    return $null
}
