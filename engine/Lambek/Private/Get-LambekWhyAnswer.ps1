function Get-LambekWhyAnswer {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Language,

        [string] $Register = 'vous'
    )

    # "pourquoi ?" after an answer: what it rested on, each thing as it was told, and the calculation when there was one
    $say = (Get-LambekLexicon -Language $Language).Dialogue.Say
    $proof = Get-LambekLastProof
    if (-not $proof) { return $say['WhyNothing'] }
    $lines = [System.Collections.Generic.List[string]]::new()
    # Last, the weakest link of the answer and how often it was right when it was checked, when it rests on more than
    # what was told: what to doubt first
    $weakest = {
        if (-not $proof.PSObject.Properties['Sources']) { return }
        $trust = Get-LambekProofTrust -Sources @($proof.Sources)
        if ($trust.Given) { return }
        $line = Format-LambekWeakestLink -Weakest $trust.Weakest -Say $say -Template 'WhyWeakest'
        if ($line) { $lines.Add($line) }
    }
    # Read, not told: where it was read, and the day the data was read
    if ($proof.PSObject.Properties['Read'] -and @($proof.Read).Count -gt 0 -and $say['WhyRead']) {
        foreach ($source in @($proof.Read | Group-Object { "$($_.Source)|$($_.Day)" })) {
            $read = $source.Group[0]
            $facts = (Get-LambekLexicon -Language $Language).Facts
            $day = $null
            if ($facts) { $day = Format-LambekFactDate -Value "$($read.Day)" -Precision '11' -Facts $facts }
            if (-not $day) { $day = "$($read.Day)" }
            $lines.Add(($say['WhyRead'] -f $read.Source, $day))
            foreach ($line in $source.Group) { $lines.Add("- $($line.Line) ($($line.Id))") }
        }
        & $weakest
        return ($lines -join "`n")
    }
    # (a language that has learned no words for it lists what it rests on alone)
    if ($say['Why']) { $lines.Add($say['Why']) }
    foreach ($fact in @($proof.Facts)) { $lines.Add("- $(Format-LambekFact -Fact $fact -Language $Language -Register $Register -Bare)") }
    # (what was told of a problem, as it was said back)
    if ($proof.PSObject.Properties['Said']) { foreach ($line in @($proof.Said)) { if ($line) { $lines.Add("- $line") } } }
    # What no one told, said after it and on its own, with the source named, as the answer said it
    if ($proof.PSObject.Properties['Consulted']) { foreach ($line in @($proof.Consulted)) { if ($line) { $lines.Add($line) } } }
    if ($proof.Calculation) { $lines.Add($say['WhyCalculated'] -f $proof.Calculation) }
    & $weakest
    return ($lines -join "`n")
}
