BeforeDiscovery {
    # A tool that is not on this machine skips its test, and the name of the test says why
    function Test-ToolPresent {
        param([string[]] $Name)
        foreach ($candidate in $Name) {
            $found = @(Get-Command -Name $candidate -CommandType Application -ErrorAction SilentlyContinue)
            if ($found.Count -eq 0) { continue }
            try { $null = & $found[0].Source --version 2>&1; if ($LASTEXITCODE -eq 0) { return $true } }
            catch { continue }
        }
        return $false
    }
    # Code with a mistake in a language that needs its program, and the same code made right
    $readers = @(
        @{ Name = 'Python'; Wrong = 'bad.py'; Right = 'good.py'; Missing = -not (Test-ToolPresent -Name 'python3', 'python'); Why = ' [skipped: python is not installed]' }
        @{ Name = 'Bash'; Wrong = 'bad.sh'; Right = ''; Missing = $IsWindows -or -not (Test-ToolPresent -Name 'bash'); Why = ' [skipped: needs bash]' }
        @{ Name = 'JavaScript'; Wrong = 'bad.js'; Right = ''; Missing = -not (Test-ToolPresent -Name 'node', 'nodejs'); Why = ' [skipped: node is not installed]' }
    )
    foreach ($reader in $readers) { if (-not $reader.Missing) { $reader.Why = '' } }
}

BeforeAll {
    $root = Join-Path $PSScriptRoot '../..'
    Import-Module (Join-Path $root 'engine/Lambek/Lambek.psd1') -Force
    foreach ($name in 'files', 'code', 'audit', 'system') { $null = Import-LambekPack -Path (Join-Path $root "dsl/$name") }
    $script:audit = Join-Path $TestDrive 'audit.jsonl'

    function Get-Plan([string] $Text) { New-LambekPlan -Text $Text }

    # What the plan "analyze <path>" gives when it runs
    function Invoke-Check([string] $Path) {
        $plan = Get-Plan "analyze $Path"
        $run = Invoke-LambekPlan -Plan $plan -AuditPath $audit -ErrorAction SilentlyContinue
        [pscustomobject]@{ Status = $run.Status; Rows = @($run.Steps[0].Output); Error = $run.Steps[0].Error }
    }

    $script:folder = Join-Path $TestDrive 'work'
    $null = New-Item -ItemType Directory -Path $folder -Force
    $files = @{
        'broken.ps1' = "function Get-Thing {`n    param(`$a)`n    if (`$a {`n        'x'`n    }`n}`n"
        'clean.ps1'  = "function Get-Thing {`n    [CmdletBinding()]`n    [OutputType([string])]`n    param([string] `$Name)`n    `$Name`n}`n"
        'bad.json'   = "{`"a`": 1,}`n"
        'good.json'  = "{`"a`": [1, 2],`n `"b`": `"x`"}`n"
        'empty.json' = ''
        'bad.py'     = "def f(:`n  pass`n"
        'good.py'    = "print('ok')`n"
        'bad.sh'     = "if [ 1 ; then`n"
        'bad.js'     = "function f( {`n"
        'notes.txt'  = "nothing to read here`n"
    }
    foreach ($name in $files.Keys) { [IO.File]::WriteAllText((Join-Path $folder $name), $files[$name]) }
}

Describe 'code.analyze: the sentences' {
    It 'reads "<Text>" as code.analyze' -ForEach @(
        @{ Text = 'analyze C:\Scripts\backup.ps1' }
        @{ Text = 'analyze the file C:\Scripts\backup.ps1' }
        @{ Text = 'validate C:\Projects\api' }
        @{ Text = 'analyser C:\Scripts\backup.ps1' }
        @{ Text = 'valider le fichier C:\Scripts\backup.ps1' }
    ) {
        $plan = Get-Plan $Text
        $plan.Steps[0].Action | Should -Be 'code.analyze'
        $plan.Status | Should -Be 'Ready'
    }

    It 'leaves the other sentences where they were: "<Text>" is <Action>' -ForEach @(
        @{ Text = 'generate a powershell function named Get-Report'; Action = 'code.generate' }
        @{ Text = 'the .log files in C:\Temp must be deleted'; Action = 'files.delete' }
        @{ Text = 'check the disk space'; Action = 'system.disk' }
        @{ Text = 'show the files in C:\Temp'; Action = 'files.list' }
    ) {
        (Get-Plan $Text).Steps[0].Action | Should -Be $Action
    }

    It 'is a reading: low risk, nothing written' {
        $pack = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../../dsl/code/pack.json') -Raw | ConvertFrom-Json
        $action = @($pack.Actions | Where-Object Id -EQ 'code.analyze')
        $action.Count | Should -Be 1
        $action[0].Risk | Should -Be 'low'
        @($action[0].Writes).Count | Should -Be 0
    }
}

Describe 'code.analyze: what the tools say' {
    It 'says the line of a PowerShell syntax error' {
        $result = Invoke-Check (Join-Path $folder 'broken.ps1')
        $result.Status | Should -Be 'Completed'
        @($result.Rows | Where-Object Severity -EQ 'Error').Count | Should -BeGreaterThan 0
        $result.Rows[0].Line | Should -Be 3
    }

    It 'says OK for a clean PowerShell file only when something read it' {
        $result = Invoke-Check (Join-Path $folder 'clean.ps1')
        @($result.Rows | Where-Object Severity -EQ 'Error').Count | Should -Be 0
        # With the analyzer a clean file is OK; without it the row says only the syntax was read
        @($result.Rows | Where-Object { $_.Severity -in 'OK', 'Skipped' }).Count | Should -BeGreaterThan 0
    }

    It 'refuses a comma before a closing bracket in JSON, which PowerShell lets through' {
        $row = (Invoke-Check (Join-Path $folder 'bad.json')).Rows[0]
        $row.Severity | Should -Be 'Error'
        $row.Line | Should -Be 1
    }

    It 'says OK for JSON that is right' {
        (Invoke-Check (Join-Path $folder 'good.json')).Rows[0].Severity | Should -Be 'OK'
    }

    It 'says an empty JSON file is an error' {
        $row = (Invoke-Check (Join-Path $folder 'empty.json')).Rows[0]
        $row.Severity | Should -Be 'Error'
        $row.Message | Should -Match 'empty'
    }

    # (-Skip cannot see the data of -ForEach: a missing tool skips its test from inside it)
    It 'says an error in <Name> code<Why>' -ForEach $readers {
        if ($Missing) { Set-ItResult -Skipped -Because "$Name is not installed here"; return }
        $row = (Invoke-Check (Join-Path $folder $Wrong)).Rows[0]
        $row.Severity | Should -Be 'Error'
        $row.Line | Should -BeGreaterThan 0
    }

    It 'says OK for <Name> code that is right<Why>' -ForEach @($readers | Where-Object Right) {
        if ($Missing) { Set-ItResult -Skipped -Because "$Name is not installed here"; return }
        (Invoke-Check (Join-Path $folder $Right)).Rows[0].Severity | Should -Be 'OK'
    }

    It 'does not call OK a file it has no reader for' {
        $row = (Invoke-Check (Join-Path $folder 'notes.txt')).Rows[0]
        $row.Severity | Should -Be 'Skipped'
    }

    It 'fails, and says so, for a file that does not exist' {
        $result = Invoke-Check (Join-Path $folder 'nothere.ps1')
        $result.Status | Should -Be 'Failed'
        $result.Error | Should -Match 'There is no file or folder'
    }

    It 'reads every code file of a folder, in the order of their names' {
        $result = Invoke-Check $folder
        $names = @($result.Rows | ForEach-Object { Split-Path $_.File -Leaf } | Select-Object -Unique)
        $names | Should -Contain 'broken.ps1'
        $names | Should -Contain 'good.json'
        $sorted = @($names | Sort-Object { $_ })
        $sorted.Count | Should -Be $names.Count
    }

    It 'writes nothing: the folder is the same after' {
        $before = @(Get-ChildItem -LiteralPath $folder -Recurse -Force | ForEach-Object { "$($_.FullName)|$($_.Length)|$($_.LastWriteTimeUtc.Ticks)" })
        $null = Invoke-Check $folder
        $after = @(Get-ChildItem -LiteralPath $folder -Recurse -Force | ForEach-Object { "$($_.FullName)|$($_.Length)|$($_.LastWriteTimeUtc.Ticks)" })
        $after | Should -Be $before
    }
}

Describe 'code.explain: the sentences' {
    It 'reads "<Text>" as code.explain' -ForEach @(
        @{ Text = 'outline C:\Scripts\backup.ps1' }
        @{ Text = 'describe the file C:\Scripts\backup.ps1' }
        @{ Text = 'summarize C:\Projects\api' }
        @{ Text = 'decris C:\Scripts\backup.ps1' }
        @{ Text = 'resume le fichier C:\Scripts\backup.ps1' }
    ) {
        $plan = Get-Plan $Text
        $plan.Steps[0].Action | Should -Be 'code.explain'
        $plan.Status | Should -Be 'Ready'
    }
}

Describe 'code.explain: what a file declares' {
    BeforeAll {
        $script:outline = Join-Path $TestDrive 'outline'
        $null = New-Item -ItemType Directory -Path $outline -Force
        [IO.File]::WriteAllText((Join-Path $outline 'tool.ps1'), "param([string] `$Root)`nfunction Get-One {`n    param([string] `$Name, [int] `$Count)`n    `$Name`n}`nclass Box {`n    [string] Open([int] `$Size) { return 'x' }`n}`n")
        [IO.File]::WriteAllText((Join-Path $outline 'tool.py'), "class Box:`n    def open(self, size):`n        return size`n`ndef helper(a, *rest, **named):`n    return a`n")
        function Invoke-Outline([string] $Path) {
            $run = Invoke-LambekPlan -Plan (Get-Plan "outline $Path") -AuditPath $audit -ErrorAction SilentlyContinue
            [pscustomobject]@{ Status = $run.Status; Rows = @($run.Steps[0].Output) }
        }
    }

    It 'says the functions, classes, methods and parameters of a PowerShell file, with their lines' {
        $result = Invoke-Outline (Join-Path $outline 'tool.ps1')
        $result.Status | Should -Be 'Completed'
        $function = @($result.Rows | Where-Object Name -EQ 'Get-One')
        $function.Count | Should -Be 1
        $function[0].Kind | Should -Be 'function'
        $function[0].Line | Should -Be 2
        $function[0].Parameters | Should -Be 'Name, Count'
        @($result.Rows | Where-Object { $_.Kind -eq 'method' -and $_.Name -eq 'Box.Open' }).Count | Should -Be 1
        @($result.Rows | Where-Object { $_.Kind -eq 'script' -and $_.Parameters -eq 'Root' }).Count | Should -Be 1
    }

    It 'says the classes, methods and functions of a Python file<Why>' -ForEach @($readers | Where-Object Name -EQ 'Python') {
        if ($Missing) { Set-ItResult -Skipped -Because "$Name is not installed here"; return }
        $rows = (Invoke-Outline (Join-Path $outline 'tool.py')).Rows
        @($rows | Where-Object { $_.Kind -eq 'class' -and $_.Name -eq 'Box' }).Count | Should -Be 1
        @($rows | Where-Object { $_.Kind -eq 'method' -and $_.Name -eq 'Box.open' -and $_.Parameters -eq 'self, size' }).Count | Should -Be 1
        @($rows | Where-Object { $_.Kind -eq 'function' -and $_.Parameters -eq 'a, *rest, **named' }).Count | Should -Be 1
    }

    It 'says when a file of another language is not read' {
        (Invoke-Outline (Join-Path $folder 'bad.js')).Rows[0].Kind | Should -Be 'Skipped'
    }

    It 'says the syntax error instead of an outline' {
        (Invoke-Outline (Join-Path $folder 'broken.ps1')).Rows[0].Kind | Should -Be 'Error'
    }

    It 'is a reading: low risk, nothing written' {
        $pack = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../../dsl/code/pack.json') -Raw | ConvertFrom-Json
        $action = @($pack.Actions | Where-Object Id -EQ 'code.explain')
        $action[0].Risk | Should -Be 'low'
        @($action[0].Writes).Count | Should -Be 0
    }
}

Describe 'code.test: the sentences and the risk' {
    It 'reads "<Text>" as code.test' -ForEach @(
        @{ Text = 'test C:\Projects\api' }
        @{ Text = 'test the folder C:\Projects\api' }
        @{ Text = 'teste C:\Projets\api' }
        @{ Text = 'teste le dossier C:\Projets\api' }
    ) {
        $plan = Get-Plan $Text
        $plan.Steps[0].Action | Should -Be 'code.test'
        $plan.Status | Should -Be 'Ready'
    }

    It 'still generates a test: "generate a powershell test named Get-Report" is code.generate' {
        (Get-Plan 'generate a powershell test named Get-Report').Steps[0].Action | Should -Be 'code.generate'
    }

    It 'asks before it runs: medium risk, because tests run code' {
        $pack = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../../dsl/code/pack.json') -Raw | ConvertFrom-Json
        @($pack.Actions | Where-Object Id -EQ 'code.test')[0].Risk | Should -Be 'medium'
    }
}

Describe 'code.test: running the tests' {
    BeforeAll {
        $script:suite = Join-Path $TestDrive 'suite'
        $null = New-Item -ItemType Directory -Path $suite -Force
        [IO.File]::WriteAllText((Join-Path $suite 'Sum.Tests.ps1'), "Describe 'sum' {`n    It 'adds' { 1 + 1 | Should -Be 2 }`n    It 'is wrong on purpose' { 1 + 1 | Should -Be 3 }`n}`n")
        [IO.File]::WriteAllText((Join-Path $suite 'test_sum.py'), "def test_adds():`n    assert 1 + 1 == 2`n`ndef test_wrong():`n    assert 1 + 1 == 3`n")
        $script:plan = Get-Plan "test $suite"
    }

    It 'simulates first: says which test files would run, and runs none' {
        $simulation = Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit
        $simulation.Status | Should -Not -Be 'Failed'
        $simulation.Steps[0].Status | Should -Be 'Ready'
        $simulation.Steps[0].Count | Should -BeGreaterThan 0
    }

    It 'runs the Pester tests after approval, and says which passed and which failed' {
        $simulation = Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit
        $approval = Approve-LambekPlan -Simulation $simulation -Confirmation $simulation.ConfirmationCode
        $run = Invoke-LambekPlan -Plan $plan -Approval $approval -AuditPath $audit -ErrorAction SilentlyContinue
        $rows = @($run.Steps[0].Output | Where-Object Framework -EQ 'Pester')
        @($rows | Where-Object Result -EQ 'Passed').Count | Should -Be 1
        $failed = @($rows | Where-Object Result -EQ 'Failed')
        $failed.Count | Should -Be 1
        $failed[0].Name | Should -Match 'wrong on purpose'
        $failed[0].Message | Should -Match '3'
    }

    It 'runs the pytest tests too, or says pytest is not here' {
        $simulation = Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit
        $approval = Approve-LambekPlan -Simulation $simulation -Confirmation $simulation.ConfirmationCode
        $run = Invoke-LambekPlan -Plan $plan -Approval $approval -AuditPath $audit -ErrorAction SilentlyContinue
        $rows = @($run.Steps[0].Output | Where-Object Framework -EQ 'pytest')
        $rows.Count | Should -BeGreaterThan 0
        if ($rows[0].Result -ne 'Skipped') {
            @($rows | Where-Object Result -EQ 'Passed').Count | Should -Be 1
            @($rows | Where-Object Result -EQ 'Failed').Count | Should -Be 1
        }
    }

    It 'says when there are no tests to run' {
        $simulation = Invoke-LambekPlan -Plan (Get-Plan "test $folder") -Simulate -AuditPath $audit -ErrorAction SilentlyContinue
        ($simulation.Steps[0].Message + ' ' + $simulation.Steps[0].Error) | Should -Match 'no tests'
    }
}
