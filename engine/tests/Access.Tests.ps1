BeforeAll {
    # Lambek works only in the folders the user let it work in: each test starts with none given
    $env:LAMBEK_DATA = Join-Path $TestDrive 'data'
    $script:open = $env:LAMBEK_ACCESS
    $env:LAMBEK_ACCESS = $null
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force
    Import-LambekPack -Path "$PSScriptRoot/../../dsl/files" | Out-Null
    Import-LambekPack -Path "$PSScriptRoot/../../dsl/code" | Out-Null
    Import-LambekPack -Path "$PSScriptRoot/../../dsl/audit" | Out-Null
}

AfterAll {
    $env:LAMBEK_ACCESS = $script:open
}

Describe 'Access to the folders of this computer' {

    BeforeEach {
        $access = Join-Path $env:LAMBEK_DATA 'access.json'
        if (Test-Path -LiteralPath $access) { Remove-Item -LiteralPath $access }
        $root = Join-Path $TestDrive ([guid]::NewGuid().ToString())
        $inner = Join-Path $root 'inner'
        New-Item -Path $inner -ItemType Directory -Force | Out-Null
        Set-Content -Path (Join-Path $inner 'a.log') -Value 'a'
        Set-Content -Path (Join-Path $inner 'a.ps1') -Value 'Get-Date'
        $audit = Join-Path $root 'audit.jsonl'
    }

    It 'neither simulates nor runs in a folder not given, and says which one' {
        $plan = New-LambekPlan "list the files in ""$inner"""
        $simulation = Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit
        $simulation.Status | Should -Be 'NeedsAccess'
        $simulation.Access | Should -Be @($inner)
        @($simulation.Steps) | Should -HaveCount 0
        $execution = Invoke-LambekPlan -Plan $plan -AuditPath $audit
        $execution.Status | Should -Be 'NeedsAccess'
        @($execution.Steps) | Should -HaveCount 0
    }

    It 'says it in the words of the request, and that nothing was read' {
        $plan = New-LambekPlan "liste les fichiers dans ""$inner"""
        $answer = ConvertTo-LambekAnswer -Plan $plan -Simulation (Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit)
        $answer | Should -Match ([regex]::Escape($inner))
        $answer | Should -Match "pas encore accès"
    }

    It 'works in a folder given and in everything it holds, and the access is kept and logged' {
        Grant-LambekAccess -Path $root -Confirm:$false | Out-Null
        $plan = New-LambekPlan "list the files in ""$inner"""
        $simulation = Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit
        $simulation.Status | Should -Be 'Ready'
        $simulation.Steps[0].Count | Should -Be 2
        @(Get-LambekAccess).Path | Should -Be @($root)
        (Get-Content -LiteralPath (Join-Path $env:LAMBEK_DATA 'audit.jsonl') -Tail 1 | ConvertFrom-Json).Event | Should -Be 'Granted'
    }

    It 'asks for the folder that holds a file' {
        $plan = New-LambekPlan "analyze the file ""$(Join-Path $inner 'a.ps1')"""
        (Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit).Access | Should -Be @($inner)
    }

    It 'gives nothing above the folder given' {
        Grant-LambekAccess -Path $inner -Confirm:$false | Out-Null
        $plan = New-LambekPlan "list the files in ""$root"""
        (Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit).Access | Should -Be @($root)
    }

    It 'keeps one folder when a folder that holds it is given' {
        Grant-LambekAccess -Path $inner -Confirm:$false | Out-Null
        Grant-LambekAccess -Path $root -Confirm:$false | Out-Null
        Grant-LambekAccess -Path $inner -Confirm:$false | Out-Null
        @(Get-LambekAccess).Path | Should -Be @($root)
    }

    It 'asks again once the access is taken back' {
        Grant-LambekAccess -Path $root -Confirm:$false | Out-Null
        Revoke-LambekAccess -Path $root -Confirm:$false
        @(Get-LambekAccess) | Should -HaveCount 0
        $plan = New-LambekPlan "list the files in ""$inner"""
        (Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit).Status | Should -Be 'NeedsAccess'
    }

    It 'refuses a folder that does not exist, and a folder to take back that was never given' {
        { Grant-LambekAccess -Path (Join-Path $root 'none') -Confirm:$false } | Should -Throw '*is not a folder*'
        { Revoke-LambekAccess -Path $root -Confirm:$false } | Should -Throw '*no access*'
    }

    It 'asks nothing for a step that names no folder of this computer' {
        $plan = New-LambekPlan 'show the audit log'
        $plan.Status | Should -Be 'Ready'
        (Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit).Status | Should -Be 'Ready'
    }

    It 'asks first for the user folder when no folder is said and none is given yet' {
        $plan = New-LambekPlan 'list the files'
        (Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit).Access | Should -Be @([Environment]::GetFolderPath('UserProfile'))
    }

    It 'looks in every folder given, and only there, when no folder is said' {
        $other = Join-Path $TestDrive ([guid]::NewGuid().ToString())
        New-Item -Path $other -ItemType Directory -Force | Out-Null
        Set-Content -Path (Join-Path $other 'b.log') -Value 'b'
        Grant-LambekAccess -Path $root -Confirm:$false | Out-Null
        $plan = New-LambekPlan 'list the .log files'
        $execution = Invoke-LambekPlan -Plan $plan -AuditPath $audit
        $execution.Status | Should -Be 'Completed'
        @($execution.Steps[0].Output | ForEach-Object { Split-Path -Path $_.FullName -Leaf }) | Should -Be @('a.log')
    }

    It 'keeps its index up to date: a file added is found, a file removed is not said' {
        Grant-LambekAccess -Path $root -Confirm:$false | Out-Null
        $plan = New-LambekPlan 'list the .log files'
        (Invoke-LambekPlan -Plan $plan -AuditPath $audit).Steps[0].Output | Should -HaveCount 1
        Start-Sleep -Milliseconds 20
        Set-Content -Path (Join-Path $inner 'c.log') -Value 'c'
        Remove-Item -LiteralPath (Join-Path $inner 'a.log')
        @((Invoke-LambekPlan -Plan $plan -AuditPath $audit).Steps[0].Output | ForEach-Object { Split-Path -Path $_.FullName -Leaf }) | Should -Be @('c.log')
    }

    It 'leaves out what is hidden, as the listing of a folder does' {
        $hidden = Join-Path $root '.hidden'
        New-Item -Path $hidden -ItemType Directory -Force | Out-Null
        Set-Content -Path (Join-Path $hidden 'd.log') -Value 'd'
        Set-Content -Path (Join-Path $inner '.e.log') -Value 'e'
        if ($IsWindows) {
            (Get-Item -LiteralPath $hidden -Force).Attributes += 'Hidden'
            (Get-Item -LiteralPath (Join-Path $inner '.e.log') -Force).Attributes += 'Hidden'
        }
        Grant-LambekAccess -Path $root -Confirm:$false | Out-Null
        $everywhere = (Invoke-LambekPlan -Plan (New-LambekPlan 'list the .log files') -AuditPath $audit).Steps[0].Output
        $here = (Invoke-LambekPlan -Plan (New-LambekPlan "list the .log files in ""$root""") -AuditPath $audit).Steps[0].Output
        @($everywhere.FullName) | Should -Be @(Join-Path $inner 'a.log')
        @($here.FullName) | Should -Be @($everywhere.FullName)
    }

    It 'reads many files in one pass and says of them what it says one by one' {
        foreach ($name in 'b.txt', 'c.txt', 'd.TXT', 'none') { Set-Content -Path (Join-Path $inner $name) -Value 'same' }
        $files = @(Get-ChildItem -LiteralPath $inner -File)
        InModuleScope Lambek -Parameters @{ Files = $files } {
            param($Files)
            $fast = Get-LambekItemSummary -Items $Files
            # (with something that is not a file among them, they are read one by one)
            $slow = Get-LambekItemSummary -Items @($Files + (Get-Item -LiteralPath $Files[0].DirectoryName))
            $slow.Folders | Should -Be 1
            $slow.Folders = 0
            ($fast | ConvertTo-Json -Depth 4) | Should -BeExactly ($slow | ConvertTo-Json -Depth 4)
            $read = [LambekFileItems]::Read($Files)
            $read.Names | Should -Be @($Files | ForEach-Object { Get-LambekItemName -Item $_ })
            $read.Keys | Should -Be @($Files | ForEach-Object { Get-LambekItemKey -Item $_ })
            $read.Bytes | Should -Be $slow.Bytes
        }
    }

    It 'works everywhere with LAMBEK_ACCESS=open' {
        $env:LAMBEK_ACCESS = 'open'
        try {
            $plan = New-LambekPlan "list the files in ""$inner"""
            (Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit).Status | Should -Be 'Ready'
        }
        finally { $env:LAMBEK_ACCESS = $null }
    }
}
