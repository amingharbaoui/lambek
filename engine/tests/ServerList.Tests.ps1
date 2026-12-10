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
        Mock -ModuleName Lambek Send-LambekServerRequest { @{ Status = 'Ready'; Reason = '' } }
        $path = New-InventoryPath
        New-Item -ItemType Directory -Path (Split-Path $path) -Force | Out-Null
        Set-Content -LiteralPath $path -Value "@{ LNX01 = @{ Address = 'localhost'; Port = 2222; Transport = 'SSH'; Roots = '/srv/lab' } }"

        (Send-ServerRequest -Path $path -Params @{}).result.servers[0].status | Should -BeNullOrEmpty
        Should -Invoke -ModuleName Lambek Send-LambekServerRequest -Times 0 -Exactly

        (Send-ServerRequest -Path $path -Params @{ refresh = $true }).result.servers[0].status | Should -Be 'Ready'
        Should -Invoke -ModuleName Lambek Send-LambekServerRequest -Times 1 -Exactly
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
