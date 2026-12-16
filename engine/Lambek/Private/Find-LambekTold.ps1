function Find-LambekTold {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Asked,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $Facts
    )

    # The question is added to the logic as a rule, and the logic is run: the answers are the events it proves.
    # An answer that needed more than the event itself (Lyon is in France) comes with the events it was deduced from
    $logic = Get-LambekToldLogic -Facts $Facts
    $question = ConvertFrom-LambekLogic -Text (Get-LambekAskedRule -Asked $Asked)
    foreach ($clause in $question) { $logic.Rules.Add($clause) }
    $logic.Run()
    $answers = @($logic.Get('answer') | ForEach-Object { [int] "$($_[0])".Substring(1) } | Sort-Object -Unique)
    foreach ($index in $answers) {
        $because = [System.Collections.Generic.SortedSet[int]]::new()
        foreach ($line in $logic.Explain('answer', [string[]] @("e$index"), 8)) {
            foreach ($match in [regex]::Matches($line, '\("e(\d+)"')) {
                $other = [int] $match.Groups[1].Value
                if ($other -ne $index) { [void] $because.Add($other) }
            }
        }
        $with = @($because | ForEach-Object { $Facts[$_] })
        # A thing deduced by a rule told rests on that rule and on what made it hold
        if ($Facts[$index].PSObject.Properties['Deduced'] -and $Facts[$index].Deduced) {
            $kept = [System.Collections.Generic.List[object]]::new()
            foreach ($item in @(Get-LambekProofLeaf -Fact $Facts[$index]) + @($with | Where-Object { -not ($_.PSObject.Properties['Deduced'] -and $_.Deduced) })) { if (-not $kept.Contains($item)) { $kept.Add($item) } }
            $with = $kept.ToArray()
        }
        [pscustomobject]@{ Fact = $Facts[$index]; Because = $with }
    }
}
