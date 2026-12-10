BeforeAll {
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force

    # Writes an inventory in the test folder and returns its path
    function New-Inventory {
        param([string] $Text)
        $path = Join-Path $TestDrive "servers-$([guid]::NewGuid()).psd1"
        Set-Content -LiteralPath $path -Value $Text
        return $path
    }

    # The message of the error an inventory gives
    function Get-InventoryError {
        param([string] $Path)
        try { Get-LambekServer -Path $Path | Out-Null }
        catch { return $_.Exception.Message }
        return $null
    }

    $lab = @'
@{
    WIN01 = @{ Address = 'localhost'; Transport = 'WinRM'; Groups = 'windows', 'lab'; Roots = 'C:\LambekLab'; Protected = 'C:\LambekLab\keep' }
    LNX01 = @{ Address = 'localhost'; Port = 2222; Transport = 'SSH'; Groups = 'linux', 'lab'; Roots = '/srv/lambek-lab' }
    web02 = @{ Address = 'web02.lab.local'; Transport = 'winrm'; Groups = 'web'; Roots = 'D:\Logs', 'D:\Sites\' }
}
'@
}

Describe 'Get-LambekServer' {

    Context 'a valid inventory' {

        BeforeAll { $path = New-Inventory $lab }

        It 'returns every server, with the defaults filled in' {
            $servers = @(Get-LambekServer -Path $path)

            $servers.Name | Should -Be @('LNX01', 'WEB02', 'WIN01')
            $windows = $servers | Where-Object Name -eq 'WIN01'
            $windows.Port | Should -Be 5985
            $windows.System | Should -Be 'Windows'
            $windows.User | Should -BeNullOrEmpty
            $linux = $servers | Where-Object Name -eq 'LNX01'
            $linux.Port | Should -Be 2222
            $linux.System | Should -Be 'Linux'
            $linux.User | Should -Be 'lambek'
            $linux.Elevated | Should -BeFalse
        }

        It 'writes names in capitals, the transport as WinRM or SSH, and roots without a last separator' {
            $server = Get-LambekServer -Name web02 -Path $path

            $server.Name | Should -Be 'WEB02'
            $server.Transport | Should -Be 'WinRM'
            $server.Roots | Should -Be @('D:\Logs', 'D:\Sites')
        }

        It 'finds servers by name whatever the case, once each' {
            $servers = @(Get-LambekServer -Name win01, LNX01, WIN01 -Path $path)

            $servers.Name | Should -Be @('WIN01', 'LNX01')
        }

        It 'finds the servers of a group, once even when two groups hold them' {
            $servers = @(Get-LambekServer -Group LAB, linux -Path $path)

            $servers.Name | Should -Be @('LNX01', 'WIN01')
        }

        It 'reports a name that is not in the inventory, and still returns the others' {
            $servers = @(Get-LambekServer -Name WIN01, NOPE -Path $path -ErrorVariable problems -ErrorAction SilentlyContinue)

            $servers.Name | Should -Be 'WIN01'
            $problems.Count | Should -Be 1
            $problems[0].Exception.Message | Should -BeLike "*no server 'NOPE'*servers: LNX01, WEB02, WIN01*"
        }

        It 'reports a group that is not in the inventory' {
            { Get-LambekServer -Group db -Path $path -ErrorAction Stop } | Should -Throw "*no group 'db'*groups: lab, linux, web, windows*"
        }

        It 'takes names from the pipeline' {
            $servers = @('LNX01', 'WIN01' | Get-LambekServer -Path $path)

            $servers.Name | Should -Be @('LNX01', 'WIN01')
        }
    }

    Context 'no inventory' {

        It 'has no servers, without an error: Lambek works on this machine only' {
            @(Get-LambekServer -Path (Join-Path $TestDrive 'none.psd1')) | Should -HaveCount 0
        }
    }

    Context 'an inventory with mistakes' {

        It 'refuses a file that is not data' {
            $path = New-Inventory "@{ WIN01 = @{ Address = (Get-Date) } }"

            Get-InventoryError $path | Should -BeLike '*could not be read*'
        }

        It 'refuses a password, whatever the rest' {
            $path = New-Inventory "@{ WIN01 = @{ Address = 'a'; Transport = 'WinRM'; Roots = 'C:\Lab'; Password = 'x' } }"

            Get-InventoryError $path | Should -BeLike "*no 'Password' in the inventory*"
        }

        It 'refuses a setting it does not know, so that a typo is never ignored' {
            $path = New-Inventory "@{ WIN01 = @{ Address = 'a'; Transport = 'WinRM'; Root = 'C:\Lab' } }"
            $message = Get-InventoryError $path

            $message | Should -BeLike "*unknown setting 'Root'*"
            $message | Should -BeLike '*Roots must name at least one folder*'
        }

        It 'lists every problem of the file at once, each with its server' {
            $path = New-Inventory @'
@{
    WIN01  = @{ Address = 'a b'; Transport = 'RDP'; Roots = 'C:\Lab' }
    LNX01  = @{ Address = 'b'; Transport = 'SSH'; Port = 70000; Roots = 'C:\Lab' }
    '1BAD' = @{ Address = 'c'; Transport = 'SSH'; Roots = '/srv' }
}
'@
            $message = Get-InventoryError $path

            $message | Should -BeLike '*has 4 problems*'
            $message | Should -BeLike "*WIN01: Transport must be WinRM (Windows) or SSH (Linux), not 'RDP'*"
            $message | Should -BeLike '*LNX01: Port must be a number from 1 to 65535*'
            $message | Should -BeLike "*LNX01: Roots 'C:\Lab' must be a full Linux path*"
            $message | Should -BeLike '*1BAD: a server name starts with a letter*'
        }

        It 'refuses a whole drive or a whole disk as a place to work in' {
            $path = New-Inventory "@{ WIN01 = @{ Address = 'a'; Transport = 'WinRM'; Roots = 'C:\' }; LNX01 = @{ Address = 'b'; Transport = 'SSH'; Roots = '/' } }"
            $message = Get-InventoryError $path

            $message | Should -BeLike "*WIN01: Roots 'C:' is a whole drive*"
            $message | Should -BeLike "*LNX01: Roots '' is the whole disk*"
        }

        It 'refuses a path that climbs out with ..' {
            $path = New-Inventory "@{ LNX01 = @{ Address = 'b'; Transport = 'SSH'; Roots = '/srv/lab/../../etc' } }"

            Get-InventoryError $path | Should -BeLike '*must not contain . or .. parts*'
        }

        It 'refuses a protected folder outside the roots, with Linux paths read with their case' {
            $path = New-Inventory "@{ LNX01 = @{ Address = 'b'; Transport = 'SSH'; Roots = '/srv/lab'; Protected = '/srv/Lab/keep' } }"

            Get-InventoryError $path | Should -BeLike "*Protected '/srv/Lab/keep' is not inside one of its Roots*"
        }

        It 'takes a protected folder inside the roots, with Windows paths read without their case' {
            $path = New-Inventory "@{ WIN01 = @{ Address = 'a'; Transport = 'WinRM'; Roots = 'D:\Lab'; Protected = 'd:\LAB\keep' } }"

            (Get-LambekServer -Path $path).Protected | Should -Be 'd:\LAB\keep'
        }

        It 'keeps User and Elevated for Linux servers' {
            $path = New-Inventory "@{ WIN01 = @{ Address = 'a'; Transport = 'WinRM'; Roots = 'D:\Lab'; User = 'amin'; Elevated = `$true } }"
            $message = Get-InventoryError $path

            $message | Should -BeLike '*WIN01: User is only for SSH servers*'
            $message | Should -BeLike '*WIN01: Elevated is only for SSH servers*'
        }

        It 'checks the Linux user and the Elevated switch' {
            $path = New-Inventory "@{ LNX01 = @{ Address = 'b'; Transport = 'SSH'; Roots = '/srv/lab'; User = 'Root Admin'; Elevated = 'yes' } }"
            $message = Get-InventoryError $path

            $message | Should -BeLike "*User 'Root Admin' is not a valid Linux user name*"
            $message | Should -BeLike '*Elevated must be $true or $false*'
        }

        It 'refuses two names for the same machine' {
            $path = New-Inventory "@{ WIN01 = @{ Address = 'Host1'; Transport = 'WinRM'; Roots = 'D:\Lab' }; WIN02 = @{ Address = 'host1'; Transport = 'WinRM'; Roots = 'E:\Lab' } }"

            Get-InventoryError $path | Should -BeLike '*WIN01, WIN02: the same address, port and transport*'
        }

        It 'takes two servers on one address with different ports, like a PC and its WSL' {
            $path = New-Inventory "@{ A = @{ Address = 'localhost'; Transport = 'SSH'; Roots = '/srv/a' }; B = @{ Address = 'localhost'; Transport = 'SSH'; Port = 2222; Roots = '/srv/b' } }"

            @(Get-LambekServer -Path $path) | Should -HaveCount 2
        }

        It 'refuses a group with the name of a server' {
            $path = New-Inventory "@{ WIN01 = @{ Address = 'a'; Transport = 'WinRM'; Roots = 'D:\Lab'; Groups = 'lnx01' }; LNX01 = @{ Address = 'b'; Transport = 'SSH'; Roots = '/srv/lab' } }"

            Get-InventoryError $path | Should -BeLike "*WIN01: the group 'lnx01' has the name of a server*"
        }
    }

    Context 'the example of the repository' {

        It 'is a valid inventory' {
            $servers = @(Get-LambekServer -Path "$PSScriptRoot/../../servers.example.psd1")

            $servers.Name | Should -Be @('LNX01', 'WIN01')
        }
    }
}
