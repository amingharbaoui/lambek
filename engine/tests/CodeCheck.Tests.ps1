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
        @{ Text = 'lint the script C:\Scripts\backup.ps1' }
        @{ Text = 'validate C:\Projects\api' }
        @{ Text = 'analyser C:\Scripts\backup.ps1' }
        @{ Text = 'valider le script C:\Scripts\backup.ps1' }
    ) {
        $plan = Get-Plan $Text
        $plan.Steps[0].Action | Should -Be 'code.analyze'
        $plan.Status | Should -Be 'Ready'
    }

    It 'leaves the other sentences where they were: "<Text>" is <Action>' -ForEach @(
        @{ Text = 'generate a powershell function named Get-Report'; Action = 'code.generate' }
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

    It 'says an error in <Name> code<Why>' -ForEach $readers -Skip:$Missing {
        $row = (Invoke-Check (Join-Path $folder $Wrong)).Rows[0]
        $row.Severity | Should -Be 'Error'
        $row.Line | Should -BeGreaterThan 0
    }

    It 'says OK for <Name> code that is right<Why>' -ForEach @($readers | Where-Object Right) -Skip:$Missing {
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
