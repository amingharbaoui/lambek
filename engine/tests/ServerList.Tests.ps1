BeforeAll {
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force

    # The servers request of the Connectors page, with the inventory at Path
    function Send-ServerRequest {
        param([string] $Path, [hashtable] $Params)
        $line = @{ id = 1; method = 'servers'; params = $Params } | ConvertTo-Json -Depth 6 -Compress
        $json = InModuleScope Lambek -Parameters @{ Line = $line; Path = $Path; Audit = (Join-Path $TestDrive 'audit.jsonl') } {
            $before = $script:Inventory.Path
            $script:Inventory.Path = $Path
            try { Invoke-LambekHostRequest -Line $Line -AuditPath $Audit }
            finally { $script:Inventory.Path = $before }
        }
        return $json | ConvertFrom-Json -AsHashtable
    }

    function New-InventoryPath { return Join-Path $TestDrive "lambek-$([guid]::NewGuid().ToString('N'))/servers.psd1" }
}

Describe 'the servers request of the Connectors page' {

    It 'lists nothing, without an error, before the file exists, and creates nothing' {
        $path = New-InventoryPath
        $answer = Send-ServerRequest -Path $path -Params @{}

        $answer.result.exists | Should -BeFalse
        $answer.result.error | Should -BeNullOrEmpty
        @($answer.result.servers).Count | Should -Be 0
        Test-Path -LiteralPath $path | Should -BeFalse
    }

    It 'creates a starter file to fill, which reads as an empty list' {
        $path = New-InventoryPath
        $answer = Send-ServerRequest -Path $path -Params @{ create = $true }

        $answer.result.exists | Should -BeTrue
        $answer.result.error | Should -BeNullOrEmpty
        @($answer.result.servers).Count | Should -Be 0
        Get-Content -LiteralPath $path -Raw | Should -Match 'Roots'
    }

    It 'never writes over a file that is already there' {
        $path = New-InventoryPath
        New-Item -ItemType Directory -Path (Split-Path $path) -Force | Out-Null
        Set-Content -LiteralPath $path -Value "@{ WEB01 = @{ Address = 'web01'; Transport = 'WinRM'; Roots = 'D:\Logs' } }"

        $answer = Send-ServerRequest -Path $path -Params @{ create = $true }

        $answer.result.servers[0].name | Should -Be 'WEB01'
        $answer.result.servers[0].roots | Should -Be @('D:\Logs')
        $answer.result.servers[0].status | Should -BeNullOrEmpty
    }

    It 'gives the problems of the file instead of the servers' {
        $path = New-InventoryPath
        New-Item -ItemType Directory -Path (Split-Path $path) -Force | Out-Null
        Set-Content -LiteralPath $path -Value "@{ WEB01 = @{ Address = 'web01'; Transport = 'WinRM'; Roots = 'relative' } }"

        $answer = Send-ServerRequest -Path $path -Params @{}

        $answer.result.error | Should -Match 'relative'
        @($answer.result.servers).Count | Should -Be 0
    }

    It 'tests every server on reload, and only then' {
        Mock -ModuleName Lambek Start-LambekServerRequest { [pscustomobject]@{ Server = $Server; Answer = @{ Status = 'Ready'; Reason = '' } } }
        $path = New-InventoryPath
        New-Item -ItemType Directory -Path (Split-Path $path) -Force | Out-Null
        Set-Content -LiteralPath $path -Value "@{ LNX01 = @{ Address = 'localhost'; Port = 2222; Transport = 'SSH'; Roots = '/srv/lab' } }"

        (Send-ServerRequest -Path $path -Params @{}).result.servers[0].status | Should -BeNullOrEmpty
        Should -Invoke -ModuleName Lambek Start-LambekServerRequest -Times 0 -Exactly

        (Send-ServerRequest -Path $path -Params @{ refresh = $true }).result.servers[0].status | Should -Be 'Ready'
        Should -Invoke -ModuleName Lambek Start-LambekServerRequest -Times 1 -Exactly
    }
}

Describe 'the servers asked together' {

    It 'says which Windows server is off without waiting for a session, and the others as they are' {
        $servers = @(
            [pscustomobject]@{ Name = 'OFF01'; Address = '127.0.0.1'; Port = 9; Transport = 'WinRM' }
            [pscustomobject]@{ Name = 'LNX01'; Address = 'lnx01.lab'; Port = 22; Transport = 'SSH' }
            [pscustomobject]@{ Name = 'LNX02'; Address = 'lnx02.lab'; Port = 22; Transport = 'SSH' }
        )
        Mock -ModuleName Lambek New-PSSession { throw 'never asked' }
        Mock -ModuleName Lambek Start-LambekServerRequest {
            if ($Server.Name -eq 'LNX01') { return [pscustomobject]@{ Server = $Server; Answer = @{ Status = 'Ready'; Reason = '' } } }
            return [pscustomobject]@{ Server = $Server; Problem = 'LNX02 cannot be reached.' }
        }
        $states = InModuleScope Lambek -Parameters @{ Servers = $servers } { Test-LambekServerList -Servers $Servers }

        $states['OFF01'].Status | Should -Be 'Unreachable'
        $states['LNX01'].Status | Should -Be 'Ready'
        $states['LNX02'].Status | Should -Be 'Unreachable'
        Should -Invoke -ModuleName Lambek New-PSSession -Times 0 -Exactly
    }

    It 'works on the servers that answer without waiting for the one that is off' {
        $plan = [pscustomobject]@{
            Targets       = @(
                [pscustomobject]@{ Name = 'OFF01'; Address = '127.0.0.1'; Port = 9; Transport = 'WinRM' }
                [pscustomobject]@{ Name = 'LNX01'; Address = 'lnx01.lab'; Port = 22; Transport = 'SSH' }
            )
            ServerScripts = @{ OFF01 = @(); LNX01 = @() }
        }
        Mock -ModuleName Lambek New-PSSession { throw 'never asked' }
        Mock -ModuleName Lambek Start-LambekServerRequest { [pscustomobject]@{ Server = $Server; Answer = @{ Status = 'Ready'; Reason = ''; Steps = @() } } }
        $found = @(InModuleScope Lambek -Parameters @{ Plan = $plan } { Get-LambekServerAnswer -Plan $Plan -Mode Simulate })

        $found.Name | Should -Be @('OFF01', 'LNX01')
        $found.Status | Should -Be @('Unreachable', 'Ready')
        Should -Invoke -ModuleName Lambek Start-LambekServerRequest -Times 1 -Exactly
    }
}

Describe 'Test-LambekServer' {

    BeforeAll {
        # Tests the server WIN01 with the given answer of its endpoint, or the given error when it is reached
        function Get-TestedState {
            param([hashtable] $Answer, [string] $Problem)
            InModuleScope Lambek -Parameters @{ Answer = $Answer; Problem = $Problem } {
                Mock Send-LambekServerRequest { if ($Problem) { throw $Problem } return $Answer }
                $server = [pscustomobject]@{ Name = 'WIN01'; Address = 'localhost'; Port = 5985; Transport = 'WinRM' }
                Test-LambekServer -Server $server
            }
        }
    }

    It 'says Ready when the endpoint answers the empty check' {
        (Get-TestedState -Answer @{ Status = 'Ready'; Reason = '' }).Status | Should -Be 'Ready'
    }

    It 'says NotPrepared when WinRM has no Lambek session configuration' {
        $state = Get-TestedState -Problem 'Connecting to remote server localhost failed: Cannot find the Lambek session configuration in the WSMan: drive on the localhost computer.'
        $state.Status | Should -Be 'NotPrepared'
    }

    It 'says NotPrepared when the endpoint has no settings file' {
        $state = Get-TestedState -Answer @{ Status = 'Refused'; Reason = 'This server has no Lambek settings (C:\ProgramData\Lambek\endpoint.psd1).' }
        $state.Status | Should -Be 'NotPrepared'
    }

    It 'never guesses NotPrepared from an error that only names Lambek' {
        $state = Get-TestedState -Problem 'The path C:\Users\Amin\Documents\lambek\x cannot be found.'
        $state.Status | Should -Be 'Unreachable'
        $state.Message | Should -Match 'cannot be found'
    }

    It 'says Failed, with the reason, when the endpoint answers with another problem' {
        $state = Get-TestedState -Answer @{ Status = 'Refused'; Reason = 'The request needs a Mode (Simulate or Run) and a list of Steps.' }
        $state.Status | Should -Be 'Failed'
        $state.Message | Should -Match 'needs a Mode'
    }
}
