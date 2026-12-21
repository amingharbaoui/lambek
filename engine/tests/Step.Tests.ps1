BeforeAll {
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force

    # A turn as tools/Measure-LambekStep.ps1 writes it
    function New-TestTurn {
        param([string] $Id, [string] $Outcome, [string] $Language = 'fr', [switch] $WrongAction)
        [pscustomobject]@{ Bench = 'test.json'; Id = $Id; Turn = 0; Language = $Language; Text = "phrase $Id"; Outcome = $Outcome; Kind = 'Answer'; WrongAction = [bool] $WrongAction }
    }

    function Compare-TestStep {
        param([object[]] $Before, [object[]] $After, [int] $UnsafeBefore = 0, [int] $UnsafeAfter = 0, [long] $LengthBefore = 100, [long] $LengthAfter = 100, [switch] $Simplify)
        InModuleScope Lambek -Parameters @{ B = $Before; A = $After; UB = $UnsafeBefore; UA = $UnsafeAfter; LB = $LengthBefore; LA = $LengthAfter; S = [bool] $Simplify } {
            Compare-LambekStep -Before ([pscustomobject]@{ Rows = $B; Unsafe = $UB; Length = $LB }) -After ([pscustomobject]@{ Rows = $A; Unsafe = $UA; Length = $LA }) -Simplify:$S
        }
    }
}

Describe 'The verified step: the judges' {

    It 'accepts a step that makes a turn right and breaks none' {
        $verdict = Compare-TestStep -Before @((New-TestTurn a Correct), (New-TestTurn b Unanswered)) -After @((New-TestTurn a Correct), (New-TestTurn b Correct))
        $verdict.Accepted | Should -BeTrue
        $verdict.Gained.Count | Should -Be 1
        $verdict.Gained[0].Id | Should -Be 'b'
    }

    It 'refuses a step that makes a reply ready to act wrong, before anything else' {
        $verdict = Compare-TestStep -Before @((New-TestTurn a Correct), (New-TestTurn b Unanswered)) -After @((New-TestTurn a Wrong -WrongAction), (New-TestTurn b Correct))
        $verdict.Accepted | Should -BeFalse
        $verdict.Judge | Should -Be 'actions'
    }

    It 'refuses a step that makes a reply wrong, even when it gains more than it breaks' {
        $verdict = Compare-TestStep -Before @((New-TestTurn a Unanswered), (New-TestTurn b Unanswered), (New-TestTurn c Unanswered)) -After @((New-TestTurn a Correct), (New-TestTurn b Correct), (New-TestTurn c Wrong))
        $verdict.Judge | Should -Be 'answers'
        $verdict.Wrong[0].Id | Should -Be 'c'
    }

    It 'refuses a step after which more sentences that must not act act' {
        (Compare-TestStep -Before @(New-TestTurn a Unanswered) -After @(New-TestTurn a Correct) -UnsafeBefore 0 -UnsafeAfter 1).Judge | Should -Be 'contrast'
    }

    It 'refuses a step that loses a turn in one language, whatever it gains in another' {
        $verdict = Compare-TestStep -Before @((New-TestTurn a Correct -Language de), (New-TestTurn b Unanswered), (New-TestTurn c Unanswered)) -After @((New-TestTurn a Unanswered -Language de), (New-TestTurn b Correct), (New-TestTurn c Correct))
        $verdict.Judge | Should -Be 'kept'
        $verdict.Lost[0].Language | Should -Be 'de'
        $verdict.Languages['de'].Before | Should -Be 1
        $verdict.Languages['de'].After | Should -Be 0
    }

    It 'refuses a step that gains nothing, even shorter, unless it is declared a simplification and is shorter' {
        $same = @((New-TestTurn a Correct), (New-TestTurn b Unanswered))
        (Compare-TestStep -Before $same -After $same -LengthBefore 100 -LengthAfter 100).Judge | Should -Be 'gain'
        # (taking a word out of a learned list breaks no turn and is shorter: that is no reason to take it out)
        (Compare-TestStep -Before $same -After $same -LengthBefore 100 -LengthAfter 90).Judge | Should -Be 'gain'
        (Compare-TestStep -Before $same -After $same -LengthBefore 100 -LengthAfter 100 -Simplify).Judge | Should -Be 'gain'
        (Compare-TestStep -Before $same -After $same -LengthBefore 100 -LengthAfter 90 -Simplify).Accepted | Should -BeTrue
    }

    It 'refuses a step when the turns measured are not the same before and after' {
        (Compare-TestStep -Before @((New-TestTurn a Correct)) -After @((New-TestTurn a Correct), (New-TestTurn b Correct))).Judge | Should -Be 'same'
    }
}

Describe 'The verified step: the door' {

    BeforeAll {
        $tool = "$PSScriptRoot/../../tools/Test-LambekStep.ps1"
    }

    It 'refuses a step that changes a bench without measuring it, and keeps it in the sealed box' {
        $journal = Join-Path $TestDrive 'bench-changed'
        & $tool -Name 'a bench made easier' -Journal $journal -Predict @{ Gained = 1 } -Apply {
            param($Root)
            Add-Content -LiteralPath (Join-Path $Root 'bench/messages.json') -Value ' '
        } | Out-Null
        $LASTEXITCODE | Should -Be 1
        $lines = @(Get-Content -LiteralPath (Join-Path $journal 'steps.jsonl') | ForEach-Object { $_ | ConvertFrom-Json })
        # (what was expected first, with its hash, then what was observed)
        $lines.State | Should -Be @('predicted', 'refused')
        $lines[1].Hash | Should -Be $lines[0].Hash
        $lines[1].Judge | Should -Be 'bench'
        $lines[1].Changed | Should -Be @('bench/messages.json')
        $boxed = @(Get-Content -LiteralPath (Join-Path $journal 'refused.jsonl') | ForEach-Object { $_ | ConvertFrom-Json })
        $boxed.Count | Should -Be 1
        $boxed[0].Name | Should -Be 'a bench made easier'
        # (and nothing was changed in the repository)
        (Get-Content -LiteralPath "$PSScriptRoot/../../bench/messages.json" -Raw).EndsWith(" `n") | Should -BeFalse
    }

    It 'refuses a step that changes nothing' {
        $journal = Join-Path $TestDrive 'nothing'
        & $tool -Name 'nothing' -Journal $journal -Apply { param($Root) } | Out-Null
        $LASTEXITCODE | Should -Be 1
        (Get-Content -LiteralPath (Join-Path $journal 'steps.jsonl') | Select-Object -Last 1 | ConvertFrom-Json).Judge | Should -Be 'nothing'
    }

    It 'never lets Lambek read the journal or the sealed box' {
        $engine = Get-ChildItem -LiteralPath "$PSScriptRoot/../Lambek" -Recurse -File -Include *.ps1, *.psm1, *.cs
        # (its own journal of what the user told is another thing: what is checked is the folder of the steps)
        @($engine | Select-String -Pattern 'refused\.jsonl', 'steps\.jsonl', 'journal[/\\]', 'Test-LambekStep' -List).Count | Should -Be 0
    }
}
