function Resolve-LambekReducedQuestion {
    <#
    .SYNOPSIS
        A question about the world, answered by reducing it to s: each word has the type and the meaning it showed in
        questions whose answer is known (tools/Learn-LambekQuestions.ps1), and the answer is what these meanings give
        along the reduction, over what was told and what Lambek read in Wikidata. "When did the author who wrote Dune
        die?" is s t^l, n n^l, n, n^r t. Nothing when a word has no type there, when nothing reduces to s, or when two
        reductions do not say the same.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Text,

        [string] $Language
    )

    if (-not $Language) { return $null }
    $reader = Get-LambekQuestionReader -Language $Language
    $forms = Get-LambekFormModel -Language $Language
    if (-not $reader -or -not $forms) { return $null }
    $asked = Get-LambekAskedWorld -Language $Language
    $world = $asked.World
    $parts = [LambekQuestions]::Split($Text, $forms, $world, $reader.Common)
    if (-not $parts) { return $null }
    $reading = $reader.Read($world, $parts)
    if (-not $reading) { return $null }

    # The reduction worked out again by the grammar of the orders, which knows nothing of the meanings: s and nothing else
    $types = $reading.Types -join ' '
    $reduced = Invoke-LambekReduction -SimpleTypes @(ConvertFrom-LambekType -Type $types)
    if (@($reduced.Leftover).Count -ne 1 -or $reduced.Leftover[0] -ne 0) { return $null }

    # What somebody told about a thing goes before what Wikidata says of a thing of that name
    foreach ($step in $reading.Steps) {
        if ($step.Side -eq 'T' -and -not "$($step.Thing)".StartsWith('told:') -and (Test-LambekWorldTold -Name $reading.Parts[$step.Part].Said)) { return $null }
    }

    $label = { param($things) @($things | Select-Object -First 5 | ForEach-Object { $world.Label($_, $Language) }) -join ', ' }
    $shown = { param($meant) if ($meant.Type -eq 'n') { & $label $meant.Things } else { Format-LambekWorldDay -Value $meant.Said -Language $Language } }
    $answer = & $shown $reading.Answer
    if (-not $answer) { return $null }
    # (a thing without a name in any language Lambek reads)
    if ($reading.Answer.Type -eq 'n' -and @($reading.Answer.Things | Where-Object { $world.Label($_, $Language) -match '^Q\d+$' }).Count -gt 0) { return $null }

    # (a brother is no sister, whatever the base form of the word hides: "hermano", "hermana")
    foreach ($step in $reading.Steps) {
        if ($step.Side -in 'R', 'L' -and "$($step.Meaning)" -match '^[+-](P\d+)$' -and -not (Test-LambekRelationGender -Word $reading.Parts[$step.Part].Said -Property $Matches[1] -Language $Language -Things $step.After.Things)) { return $null }
    }

    # The answer, then each step it comes from, with where it was read
    $names = @(Get-LambekPropertyName -Language $Language)
    $lines = [Collections.Generic.List[string]]::new()
    foreach ($step in $reading.Steps) {
        $meaning = "$($step.Meaning)"
        if ($step.Side -in 'T', 'J', 'S' -or $meaning -eq 'one' -or $meaning -like 'k:*') { continue }
        if ($meaning -match '^(\+|-|t:)(P\d+)$') {
            $back = $Matches[1] -eq '-'
            $property = $Matches[2]
            $name = @($names | Where-Object { $_.Property -eq $property -and $_.Label } | ForEach-Object Name | Select-Object -First 1)
            if ($name.Count -eq 0) { $name = @($names | Where-Object Property -EQ $property | ForEach-Object Name | Select-Object -First 1) }
            $from = & $label $step.Before.Things
            $to = & $shown $step.After
            # (of all the films of an actor, the ones that are the answer, or a few)
            if ($step.After.Type -eq 'n' -and @($step.After.Things).Count -gt 3) {
                $few = @($step.After.Things | Where-Object { $reading.Answer.Type -eq 'n' -and $_ -in $reading.Answer.Things })
                $to = $(if ($few.Count -gt 0) { & $label $few } else { "$(& $label @($step.After.Things | Select-Object -First 3))..." })
            }
            if (-not $to) { return $null }
            # (told: the sentence it was told in)
            $told = @(foreach ($a in $step.Before.Things) {
                    foreach ($b in @($(if ($step.After.Type -eq 'n') { $step.After.Things } else { $step.After.Said }))) {
                        $one = $world.Label($a, $Language)
                        $other = $(if ($step.After.Type -eq 'n') { $world.Label($b, $Language) } else { $b })
                        $key = $(if ($back) { "$other|$property|$one" } else { "$one|$property|$other" })
                        if ($asked.Said.ContainsKey($key)) { $asked.Said[$key] }
                    }
                })
            $where = $(if ($told.Count -gt 0) { (@($told | Select-Object -Unique -First 3 | ForEach-Object { "`"$_`"" }) -join ', ') } elseif ($asked.Day) { "Wikidata, $($asked.Day)" } else { 'Wikidata' })
            if ($back) { $lines.Add("- $to -> $name -> $from ($where)") } else { $lines.Add("- $from -> $name -> $to ($where)") }
        }
        else {
            # What was put in order, by its days
            $order = @($step.After.Order | Where-Object { $_ } | Select-Object -First 4 | ForEach-Object { $world.Label($_, $Language) })
            if ($order.Count -gt 1) { $lines.Add("- $($order -join ' > ')") }
        }
    }
    [pscustomobject]@{
        Language = $Language
        Reply    = "$($answer.Substring(0, 1).ToUpperInvariant())$($answer.Substring(1)).`n$($lines -join "`n")"
        Types    = $types
        Steps    = $reading.Steps
        Answer   = $reading.Answer
    }
}
