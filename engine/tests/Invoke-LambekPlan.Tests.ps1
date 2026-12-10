BeforeAll {
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force
    Import-LambekPack -Path "$PSScriptRoot/../../dsl/files" | Out-Null
    Import-LambekPack -Path "$PSScriptRoot/../../dsl/code" | Out-Null
}

Describe 'Invoke-LambekPlan' {

    BeforeEach {
        $root = Join-Path $TestDrive ([guid]::NewGuid().ToString())
        $source = Join-Path $root 'src'
        $archive = Join-Path $root 'archive'
        $audit = Join-Path $root 'audit.jsonl'

        New-Item -Path $source -ItemType Directory -Force | Out-Null
        Set-Content -Path (Join-Path $source 'a.log') -Value 'a'
        Set-Content -Path (Join-Path $source 'b.log') -Value 'b'
        Set-Content -Path (Join-Path $source 'c.tmp') -Value 'c'

        $text = "create the folder ""$archive"" then move the .log files in ""$source"" to ""$archive"" then delete the .tmp files in ""$source"""
        $plan = New-LambekPlan $text
    }

    Context 'Simulation' {
        It 'lists what each step would touch' {
            $simulation = Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit
            $simulation.Status | Should -Be 'Ready' -Because ($simulation.Steps.Message -join ' ')
            $simulation.Steps[1].Count | Should -Be 2
            $simulation.Steps[2].Affected | Should -Be @((Join-Path $source 'c.tmp'))
        }

        It 'changes nothing' {
            Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit | Out-Null
            Test-Path $archive | Should -BeFalse
            @(Get-ChildItem -Path $source).Count | Should -Be 3
        }

        It 'asks for no code when what it deletes goes to the trash' {
            $simulation = Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit
            $simulation.Risk | Should -Be 'high'
            $simulation.Asks | Should -BeTrue
            $simulation.Final | Should -BeFalse
            $simulation.ConfirmationCode | Should -BeNullOrEmpty
        }

        It 'asks for the number of files as the code when they would go for good' {
            $permanent = New-LambekPlan "delete the .log files in ""$source"" permanently"
            $simulation = Invoke-LambekPlan -Plan $permanent -Simulate -AuditPath $audit
            $simulation.Final | Should -BeTrue
            $simulation.ConfirmationCode | Should -Be '2'
        }

        It 'fails when a folder does not exist' {
            $missing = New-LambekPlan "delete the .log files in ""$(Join-Path $root 'nothing')"""
            $simulation = Invoke-LambekPlan -Plan $missing -Simulate -AuditPath $audit
            $simulation.Status | Should -Be 'Failed'
            $simulation.Steps[0].Message | Should -BeLike 'Cannot find path*'
        }

        It 'refuses a plan that is not ready' {
            $notReady = New-LambekPlan 'move the files'
            { Invoke-LambekPlan -Plan $notReady -Simulate -AuditPath $audit } | Should -Throw '*ready*'
        }
    }

    Context 'Approval' {
        It 'needs the confirmation code for a plan that cannot be undone' {
            $permanent = New-LambekPlan "delete the .log files in ""$source"" permanently"
            $simulation = Invoke-LambekPlan -Plan $permanent -Simulate -AuditPath $audit
            { Approve-LambekPlan -Simulation $simulation -AuditPath $audit } | Should -Throw '*confirmation code*'
            { Approve-LambekPlan -Simulation $simulation -Confirmation 'WRONG' -AuditPath $audit } | Should -Throw
        }

        It 'approves with the right code' {
            $permanent = New-LambekPlan "delete the .log files in ""$source"" permanently"
            $simulation = Invoke-LambekPlan -Plan $permanent -Simulate -AuditPath $audit
            $approval = Approve-LambekPlan -Simulation $simulation -Confirmation '2' -AuditPath $audit
            $approval.PlanHash | Should -Be $permanent.PlanHash
        }

        It 'approves a change that can be undone without a code' {
            $simulation = Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit
            (Approve-LambekPlan -Simulation $simulation -AuditPath $audit).PlanHash | Should -Be $plan.PlanHash
        }

        It 'approves a low-risk plan without a code' {
            $list = New-LambekPlan "list the files in ""$source"""
            $simulation = Invoke-LambekPlan -Plan $list -Simulate -AuditPath $audit
            $simulation.ConfirmationCode | Should -BeNullOrEmpty
            { Approve-LambekPlan -Simulation $simulation -AuditPath $audit } | Should -Not -Throw
        }

        It 'asks for nothing before a plan that only reads, and still asks before one that changes files' {
            $list = New-LambekPlan "list the files in ""$source"""
            $read = Invoke-LambekPlan -Plan $list -Simulate -AuditPath $audit
            ConvertTo-LambekAnswer -Plan $list -Simulation $read | Should -Not -BeLike '*go ahead*'
            $move = New-LambekPlan "move the .log files in ""$source"" to ""$archive"""
            $change = Invoke-LambekPlan -Plan $move -Simulate -AuditPath $audit
            $change.Risk | Should -Be 'medium'
            ConvertTo-LambekAnswer -Plan $move -Simulation $change | Should -BeLike '*go ahead*'
        }

        It 'runs a copy that writes over nothing without asking, and asks before one that would' {
            $copy = New-LambekPlan "copy the .log files in ""$source"" to ""$archive"""
            New-Item -Path $archive -ItemType Directory -Force | Out-Null
            $new = Invoke-LambekPlan -Plan $copy -Simulate -AuditPath $audit
            $new.Risk | Should -Be 'medium'
            $new.Asks | Should -BeFalse
            ConvertTo-LambekAnswer -Plan $copy -Simulation $new | Should -Not -BeLike '*go ahead*'

            Set-Content -Path (Join-Path $archive 'a.log') -Value 'older'
            $over = Invoke-LambekPlan -Plan $copy -Simulate -AuditPath $audit
            $over.Asks | Should -BeTrue
            ConvertTo-LambekAnswer -Plan $copy -Simulation $over | Should -BeLike '*go ahead*'
        }

        It 'still asks before a move or a deletion, which take something away' {
            $move = New-LambekPlan "move the .log files in ""$source"" to ""$archive"""
            New-Item -Path $archive -ItemType Directory -Force | Out-Null
            (Invoke-LambekPlan -Plan $move -Simulate -AuditPath $audit).Asks | Should -BeTrue
            (Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit).Asks | Should -BeTrue
        }
    }

    Context 'Execution' {
        BeforeEach {
            $simulation = Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit
            $approval = Approve-LambekPlan -Simulation $simulation -Confirmation $simulation.ConfirmationCode -AuditPath $audit
        }

        It 'runs every step in order' {
            $result = Invoke-LambekPlan -Plan $plan -Approval $approval -AuditPath $audit
            $result.Status | Should -Be 'Completed' -Because (($result.Steps.Error + $result.Reason) -join ' ')
            $result.Steps.Status | Should -Be @('Completed', 'Completed', 'Completed')

            Test-Path (Join-Path $archive 'a.log') | Should -BeTrue
            Test-Path (Join-Path $archive 'b.log') | Should -BeTrue
            @(Get-ChildItem -Path $source).Count | Should -Be 0
        }

        It 'runs a low-risk plan without approval' {
            $list = New-LambekPlan "list the files in ""$source"""
            $result = Invoke-LambekPlan -Plan $list -AuditPath $audit
            $result.Status | Should -Be 'Completed'
            $result.Steps[0].Output.Count | Should -Be 3
        }

        It 'returns generated code without running it' {
            $code = New-LambekPlan 'generate a powershell function named Get-Report'
            $result = Invoke-LambekPlan -Plan $code -AuditPath $audit
            $result.Steps[0].Output[0] | Should -BeLike 'function Get-Report*'
        }
    }

    Context 'Plan binding' {
        BeforeEach {
            $simulation = Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit
            $approval = Approve-LambekPlan -Simulation $simulation -Confirmation $simulation.ConfirmationCode -AuditPath $audit
        }

        It 'refuses a high-risk plan without approval' {
            $result = Invoke-LambekPlan -Plan $plan -AuditPath $audit
            $result.Status | Should -Be 'Refused'
            Test-Path $archive | Should -BeFalse
        }

        It 'refuses a script changed after approval' {
            $plan.Steps[2].Script = $plan.Steps[2].Script.Replace("'.tmp'", "'.log'")
            $result = Invoke-LambekPlan -Plan $plan -Approval $approval -AuditPath $audit
            $result.Status | Should -Be 'Refused'
            $result.Reason | Should -BeLike '*changed*'
        }

        It 'refuses an approval made for another plan' {
            $other = New-LambekPlan "delete the .tmp files in ""$source"""
            $result = Invoke-LambekPlan -Plan $other -Approval $approval -AuditPath $audit
            $result.Status | Should -Be 'Refused'
        }

        It 'refuses when the files changed since the approval' {
            Set-Content -Path (Join-Path $source 'new.log') -Value 'new'
            $result = Invoke-LambekPlan -Plan $plan -Approval $approval -AuditPath $audit
            $result.Status | Should -Be 'Refused'
            $result.Reason | Should -BeLike '*files changed*'
            Test-Path $archive | Should -BeFalse
        }

        It 'refuses an expired approval' {
            $approval.ExpiresAt = [datetime]::UtcNow.AddMinutes(-1)
            (Invoke-LambekPlan -Plan $plan -Approval $approval -AuditPath $audit).Reason | Should -BeLike '*expired*'
        }
    }

    Context 'Audit log' {
        It 'records every event in a valid chain' {
            $simulation = Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit
            $approval = Approve-LambekPlan -Simulation $simulation -Confirmation $simulation.ConfirmationCode -AuditPath $audit
            Invoke-LambekPlan -Plan $plan -Approval $approval -AuditPath $audit | Out-Null

            $events = Get-Content $audit | ForEach-Object { ($_ | ConvertFrom-Json).Event }
            $events | Should -Be @('Simulated', 'Approved', 'StepCompleted', 'StepCompleted', 'StepCompleted', 'Completed')
            (Test-LambekAudit -Path $audit).IsValid | Should -BeTrue
        }

        It 'detects a changed entry' {
            Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit | Out-Null
            Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit | Out-Null

            $lines = Get-Content $audit
            $lines[0] = $lines[0] -replace '"Detail":"[^"]*"', '"Detail":"Hidden"'
            Set-Content -Path $audit -Value $lines

            $check = Test-LambekAudit -Path $audit
            $check.IsValid | Should -BeFalse
            $check.BrokenAt | Should -Be 1
        }

        It 'detects a removed entry' {
            1..3 | ForEach-Object { Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit | Out-Null }

            $lines = Get-Content $audit
            Set-Content -Path $audit -Value @($lines[0], $lines[2])

            (Test-LambekAudit -Path $audit).BrokenAt | Should -Be 2
        }
    }

    Context 'A place that is not there yet, and what the answer says' {
        BeforeAll {
            function Invoke-Whole {
                param([string] $Text, [string] $Audit)
                $whole = New-LambekPlan $Text
                $whole.Status | Should -Be 'Ready' -Because "$Text should be read"
                $simulation = Invoke-LambekPlan -Plan $whole -Simulate -AuditPath $Audit
                $approval = Approve-LambekPlan -Simulation $simulation -Confirmation $simulation.ConfirmationCode -AuditPath $Audit
                $run = Invoke-LambekPlan -Plan $whole -Approval $approval -AuditPath $Audit
                [pscustomobject]@{ Run = $run; Answer = (ConvertTo-LambekAnswer -Plan $whole -Execution $run -Brief) }
            }
        }

        It 'moves several files into a folder it creates, never into a file of that name' {
            $new = Join-Path $root 'new'
            $done = Invoke-Whole -Text "move the .log files in ""$source"" to ""$new""" -Audit $audit
            $done.Run.Status | Should -Be 'Completed'
            Test-Path -LiteralPath $new -PathType Container | Should -BeTrue
            @(Get-ChildItem -LiteralPath $new -File).Name | Should -Be @('a.log', 'b.log')
            $done.Answer | Should -Match 'moved 2 files'
        }

        It 'stops before touching anything when a file has the name of the folder' {
            $file = Join-Path $root 'taken'
            Set-Content -LiteralPath $file -Value 'mine'
            $done = Invoke-Whole -Text "move the .log files in ""$source"" to ""$file""" -Audit $audit
            $done.Run.Status | Should -Be 'Failed'
            Get-Content -LiteralPath $file | Should -Be 'mine'
            @(Get-ChildItem -LiteralPath $source -Filter '*.log').Count | Should -Be 2
        }

        It 'reads a name said after "named" with no extension, and says what it made' {
            $done = Invoke-Whole -Text "create a folder named reports in ""$root""" -Audit $audit
            Test-Path -LiteralPath (Join-Path $root 'reports') -PathType Container | Should -BeTrue
            $done.Answer | Should -Match 'created 1 folder'
        }

        It 'says a file renamed is renamed' {
            $done = Invoke-Whole -Text "rename ""$(Join-Path $source 'c.tmp')"" to c-old.tmp" -Audit $audit
            Test-Path -LiteralPath (Join-Path $source 'c-old.tmp') | Should -BeTrue
            $done.Answer | Should -Match 'renamed 1 file'
            $done.Answer | Should -Not -Match 'Nothing'
        }

        It 'says in Dutch the participle its treebank saw' {
            $done = Invoke-Whole -Text "verwijder de .log bestanden in ""$source""" -Audit $audit
            $done.Answer | Should -Match 'verwijderd\.'
        }
    }
}
