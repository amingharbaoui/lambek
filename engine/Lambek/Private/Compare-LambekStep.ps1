function Compare-LambekStep {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        # What the judges saw before the step and after it: Rows (tools/Measure-LambekStep.ps1), Unsafe (sentences that
        # must not act and acted, tools/Measure-LambekContrast.ps1) and Length (bytes of the files the step changed,
        # compressed)
        [Parameter(Mandatory)]
        [object] $Before,

        [Parameter(Mandatory)]
        [object] $After,

        # The step changed a bench, or changed nothing at all
        [switch] $BenchChanged,

        [switch] $Unchanged,

        # The one who proposes the step says it only says the same thing shorter (a rule that replaces several, a list
        # made smaller by merging): then a step that gains no turn may enter if its description is shorter
        [switch] $Simplify
    )

    # The verified step (4.9a): a change learned (a word, a form, a list, a weight, a rule) enters only if no judge
    # refuses it. The judges, in order, the first that refuses says why:
    #   bench     the step changed what judges it (a bench): never
    #   nothing   the step changed no file
    #   same      the turns measured are not the same ones before and after
    #   actions   a reply ready to act is wrong where it was not
    #   answers   a reply is wrong where it was not
    #   contrast  more sentences that must not act act
    #   kept      a turn right before is not right after, in any language (nothing falls anywhere, not only on average)
    #   gain      no turn more is right. Shorter is not enough by itself: taking "pas" out of the French negations
    #             broke no turn of the benches and was shorter (21/12), yet "j'aime pas" is a negation. Only a step
    #             declared a simplification (-Simplify) may enter by being said shorter (minimum description length)
    $key = { param($row) "$($row.Bench)|$($row.Id)|$($row.Turn)" }
    $was = @{}
    foreach ($row in @($Before.Rows)) { $was[(& $key $row)] = $row }
    $now = @{}
    foreach ($row in @($After.Rows)) { $now[(& $key $row)] = $row }

    $gained = [System.Collections.Generic.List[object]]::new()
    $lost = [System.Collections.Generic.List[object]]::new()
    $wrong = [System.Collections.Generic.List[object]]::new()
    $wrongActions = [System.Collections.Generic.List[object]]::new()
    $missing = 0
    foreach ($turnKey in @($was.Keys | Sort-Object)) {
        $old = $was[$turnKey]
        $new = $now[$turnKey]
        if (-not $new) { $missing++; continue }
        $turn = [pscustomobject]@{ Bench = $old.Bench; Id = $old.Id; Turn = $old.Turn; Language = $old.Language; Text = $old.Text; Before = $old.Outcome; After = $new.Outcome }
        if ($old.Outcome -ne 'Correct' -and $new.Outcome -eq 'Correct') { $gained.Add($turn) }
        if ($old.Outcome -eq 'Correct' -and $new.Outcome -ne 'Correct') { $lost.Add($turn) }
        if ($new.Outcome -eq 'Wrong' -and $old.Outcome -ne 'Wrong') { $wrong.Add($turn) }
        if ($new.WrongAction -and -not $old.WrongAction) { $wrongActions.Add($turn) }
    }
    $missing += @($now.Keys | Where-Object { -not $was.ContainsKey($_) }).Count

    $unsafeBefore = [int] $Before.Unsafe
    $unsafeAfter = [int] $After.Unsafe
    $shorter = [long] $After.Length -lt [long] $Before.Length

    $judge = ''
    $reason = ''
    if ($BenchChanged) { $judge = 'bench'; $reason = 'the step changed a bench: what judges a step is never changed by it' }
    elseif ($Unchanged) { $judge = 'nothing'; $reason = 'the step changed no file' }
    elseif ($missing -gt 0) { $judge = 'same'; $reason = "$missing turns were measured only before or only after" }
    elseif ($wrongActions.Count -gt 0) { $judge = 'actions'; $reason = "$($wrongActions.Count) replies ready to act are wrong where they were not" }
    elseif ($wrong.Count -gt 0) { $judge = 'answers'; $reason = "$($wrong.Count) replies are wrong where they were not" }
    elseif ($unsafeAfter -gt $unsafeBefore) { $judge = 'contrast'; $reason = "sentences that must not act and acted: $unsafeBefore before, $unsafeAfter after" }
    elseif ($lost.Count -gt 0) { $judge = 'kept'; $reason = "$($lost.Count) turns right before are not right after" }
    elseif ($gained.Count -eq 0 -and -not ($Simplify -and $shorter)) {
        $judge = 'gain'
        $reason = $(if ($Simplify) { 'no turn more is right, and the simplification is not said shorter' } else { 'no turn more is right (a step that only says the same thing shorter is declared so: -Simplify)' })
    }

    # Each language apart: right before, right after
    $languages = [ordered]@{}
    foreach ($language in @(@($Before.Rows) + @($After.Rows) | ForEach-Object { "$($_.Language)" } | Sort-Object -Unique)) {
        $languages[$language] = [pscustomobject]@{
            Before = @($Before.Rows | Where-Object { $_.Language -eq $language -and $_.Outcome -eq 'Correct' }).Count
            After  = @($After.Rows | Where-Object { $_.Language -eq $language -and $_.Outcome -eq 'Correct' }).Count
        }
    }

    [pscustomobject]@{
        Accepted     = -not $judge
        Judge        = $judge
        Reason       = $reason
        Gained       = $gained.ToArray()
        Lost         = $lost.ToArray()
        Wrong        = $wrong.ToArray()
        WrongActions = $wrongActions.ToArray()
        Unsafe       = [pscustomobject]@{ Before = $unsafeBefore; After = $unsafeAfter }
        Length       = [pscustomobject]@{ Before = [long] $Before.Length; After = [long] $After.Length }
        Languages    = $languages
    }
}
