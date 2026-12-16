function Read-LambekSpeech {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Text,

        [Parameter(Mandatory)]
        [string] $Language
    )

    # The second Lambek: it has the text, nothing else. It finds the answer word, which part is the conclusion and
    # which the reasons (by the words that tie them: "donc" before the conclusion, "car", "puisque", ":" before the
    # reasons), cuts the reasons where they are joined, says again who "c'est", "il", "elle" are (the one named before,
    # when there is only one), and reads each part with the grammar. Every way of cutting the reasons that reads is
    # followed: if two read differently, the text is ambiguous and nothing is read. Then it reasons on what it read:
    # does the conclusion follow from the reasons?
    $data = Get-LambekSpeechData -Language $Language
    if (-not $data) { return $null }
    $listen = $data['Listener']
    $rest = $Text.Trim()
    if ($rest.EndsWith('.')) { $rest = $rest.Substring(0, $rest.Length - 1) }
    $verdict = $null
    foreach ($entry in @($data['Verdicts'].GetEnumerator() | Sort-Object { - "$($_.Value)".Length }, { $_.Key })) {
        foreach ($separator in @($listen['Separators'])) {
            $head = "$($entry.Value)$separator"
            if ($rest.StartsWith($head, [System.StringComparison]::OrdinalIgnoreCase)) { $verdict = $entry.Key; $rest = $rest.Substring($head.Length); break }
        }
        if ($verdict) { break }
    }
    if (-not $verdict) { return $null }

    # The conclusion and the reasons
    $conclusion = $null
    $because = $null
    $first = $true
    foreach ($marker in @($listen['Reasons'])) {
        $at = $rest.IndexOf("$marker", [System.StringComparison]::OrdinalIgnoreCase)
        if ($at -gt 0) { $conclusion = $rest.Substring(0, $at); $because = $rest.Substring($at + "$marker".Length); break }
    }
    if (-not $because) {
        foreach ($marker in @($listen['Conclusion'])) {
            $at = $rest.IndexOf("$marker", [System.StringComparison]::OrdinalIgnoreCase)
            if ($at -gt 0) { $because = $rest.Substring(0, $at); $conclusion = $rest.Substring($at + "$marker".Length); $first = $false; break }
        }
    }
    if (-not $because -or -not $conclusion) { return $null }

    # Where the reasons may be cut, and every way of cutting them
    $joins = @($listen['Joins'] | Sort-Object { - "$_".Length }, { "$_" } | ForEach-Object { [regex]::Escape("$_") })
    $pieces = [regex]::Split($because, "($($joins -join '|'))")
    $parts = @(for ($i = 0; $i -lt $pieces.Count; $i += 2) { $pieces[$i] })
    $glue = @(for ($i = 1; $i -lt $pieces.Count; $i += 2) { $pieces[$i] })
    if ($parts.Count -gt 8) { return $null }
    $readings = [System.Collections.Generic.Dictionary[string, object]]::new()
    for ($mask = 0; $mask -lt [math]::Pow(2, $parts.Count - 1); $mask++) {
        $clauses = [System.Collections.Generic.List[string]]::new()
        $current = $parts[0]
        for ($i = 1; $i -lt $parts.Count; $i++) {
            if ($mask -band (1 -shl ($i - 1))) { $clauses.Add($current); $current = $parts[$i] } else { $current += $glue[$i - 1] + $parts[$i] }
        }
        $clauses.Add($current)
        $heard = Read-LambekSpeechClause -Conclusion $conclusion -Reasons $clauses.ToArray() -First:$first -Language $Language
        if ($heard -and -not $readings.ContainsKey($heard.Key)) { $readings[$heard.Key] = $heard }
    }
    if ($readings.Count -ne 1) { return $null }
    $heard = @($readings.Values)[0]

    # What follows from what was read: the conclusion, sure, from the reasons (what is supposed is only read)
    $follows = $true
    if ($verdict -in 'yes', 'no') {
        $atoms = @{}
        $statements = [LambekCategoryStatement[]] @($heard.Items | ForEach-Object { ConvertTo-LambekCategoryStatement -Item $_ -Atoms $atoms })
        $asks = @{ is = 'askis', $false; isnot = 'askis', $true; does = 'askdoes', $false; doesnot = 'askdoes', $true; all = 'askall', $false; no = 'askno', $false; some = 'asksome', $false; somenot = 'asksomenot', $false }
        $ask = $asks["$($heard.Conclusion.Kind)"]
        $follows = $false
        if ($ask -and [LambekCategories]::Satisfiable($statements)) {
            $question = [pscustomobject]@{ Kind = $ask[0]; Subject = $heard.Conclusion.Subject; Individual = $heard.Conclusion.Individual; Predicate = $heard.Conclusion.Predicate }
            $individual = $(if ($heard.Conclusion.Individual) { $heard.Conclusion.Individual.Key } else { '' })
            $opposite = Get-LambekCategoryOpposite -Item $question -Atoms $atoms -Individual $individual -No:$ask[1]
            $follows = [LambekCategories]::Follows($statements, $opposite)
        }
    }
    return [pscustomobject]@{
        Verdict    = $verdict
        Conclusion = Get-LambekCategorySignature -Item $heard.Conclusion
        Reasons    = (@($heard.Items | ForEach-Object { Get-LambekCategorySignature -Item $_ } | Sort-Object) -join "`n")
        Clauses    = $heard.Clauses
        Said       = $heard.Said
        Because    = $heard.Because
        Follows    = $follows
    }
}
