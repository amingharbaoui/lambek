BeforeAll {
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force
    Import-LambekPack -Path "$PSScriptRoot/../../dsl/files" | Out-Null

    $module = Get-Module Lambek
    $saved = & $module { $script:Inventory.Path }
    $inventory = Join-Path $TestDrive 'servers.psd1'
    Copy-Item -LiteralPath "$PSScriptRoot/../../servers.example.psd1" -Destination $inventory
    & $module { param($path) $script:Inventory.Path = $path } $inventory

    # The servers a request is for, as the reader finds them
    function Find-Target {
        param([string] $Text)
        & $module { param($text, $path) Find-LambekServerTarget -Text $text -Servers @(Read-LambekInventory -Path $path) } $Text $inventory
    }

    function Get-TargetName {
        param($Plan)
        if (-not $Plan.PSObject.Properties['Targets']) { return @() }
        return @($Plan.Targets | ForEach-Object Name)
    }
}

AfterAll {
    & $module { param($path) $script:Inventory.Path = $path } $saved
}

Describe 'Find-LambekServerTarget' {

    It 'finds "all servers" in <Language>, with the words that join it' -ForEach @(
        @{ Language = 'fr'; Text = 'supprime les fichiers .log sur tous les serveurs'; Rest = 'supprime les fichiers .log' }
        @{ Language = 'en'; Text = 'delete the .log files on all servers'; Rest = 'delete the .log files' }
        @{ Language = 'de'; Text = 'lösche die .log Dateien auf allen Servern'; Rest = 'lösche die .log Dateien' }
        @{ Language = 'es'; Text = 'borra los archivos .log en todos los servidores'; Rest = 'borra los archivos .log' }
        @{ Language = 'it'; Text = 'elimina i file .log su tutti i server'; Rest = 'elimina i file .log' }
        @{ Language = 'nl'; Text = 'verwijder de .log bestanden op alle servers'; Rest = 'verwijder de .log bestanden' }
        @{ Language = 'pt'; Text = 'apaga os ficheiros .log em todos os servidores'; Rest = 'apaga os ficheiros .log' }
    ) {
        $target = Find-Target $Text

        $target.Servers.Name | Should -Be @('LNX01', 'WIN01')
        $target.All | Should -BeTrue
        $target.Rest | Should -Be $Rest
    }

    It 'finds servers by name, whatever the case, and a list of them' {
        $target = Find-Target 'liste les fichiers de C:\LambekLab sur lnx01 et WIN01'

        $target.Servers.Name | Should -Be @('LNX01', 'WIN01')
        $target.Said | Should -Be 'sur lnx01 et WIN01'
        $target.Rest | Should -Be 'liste les fichiers de C:\LambekLab'
    }

    It 'finds the servers of a group named with the word for servers' {
        $target = Find-Target 'list the files on the linux servers'

        $target.Servers.Name | Should -Be 'LNX01'
        $target.Rest | Should -Be 'list the files'
    }

    It 'keeps the mark that ends the sentence' {
        (Find-Target 'supprime les .log dans C:\LambekLab sur WIN01.').Rest | Should -Be 'supprime les .log dans C:\LambekLab.'
    }

    It 'never takes a name inside a path for a server' {
        Find-Target 'supprime les .log dans C:\LambekLab\WIN01' | Should -BeNullOrEmpty
    }

    It 'says when the word for servers names none of them' {
        $target = Find-Target 'supprime les .log sur le serveur'

        $target.Ask | Should -BeTrue
        $target.Servers | Should -HaveCount 0
    }

    It 'finds nothing in a request that names no server' {
        Find-Target 'liste les fichiers de C:\LambekLab' | Should -BeNullOrEmpty
    }
}

Describe 'New-LambekPlan with servers' {

    It 'plans the request without the servers, and keeps them as its targets' {
        $plan = New-LambekPlan 'supprime les fichiers .log dans C:\LambekLab sur WIN01'

        Get-TargetName $plan | Should -Be 'WIN01'
        $plan.Status | Should -Be 'Ready'
        $plan.Steps[0].Action | Should -Be 'files.delete'
        $plan.Steps[0].Parameters.Path | Should -Be 'C:\LambekLab'
    }

    It 'says the servers' {
        New-LambekPlan 'list the files in /srv/lambek-lab on LNX01' | ConvertTo-LambekAnswer -Brief | Should -BeLike '*On LNX01.*'
    }

    It 'never simulates a plan for a server on this machine, even when the server cannot be reached' {
        Mock -ModuleName Lambek Invoke-LambekSandbox { throw 'ran here' }
        Mock -ModuleName Lambek Start-LambekServerRequest { throw 'LNX01: ssh: connect to host localhost port 2222: Connection refused' }
        $plan = New-LambekPlan 'list the files in /srv/lambek-lab on LNX01'
        $simulation = Invoke-LambekPlan -Plan $plan -Simulate -AuditPath (Join-Path $TestDrive 'audit.jsonl')

        $simulation.Status | Should -Be 'Failed'
        $simulation.Servers[0].Reason | Should -BeLike '*Connection refused*'
        Should -Invoke -ModuleName Lambek Invoke-LambekSandbox -Times 0 -Exactly
    }

    It 'puts the servers in the hash of the plan, so a yes for one is never a yes for another' {
        $one = New-LambekPlan 'liste les fichiers de C:\LambekLab sur WIN01'
        $here = New-LambekPlan 'liste les fichiers de C:\LambekLab'

        $one.PlanHash | Should -Not -Be $here.PlanHash
    }

    It 'asks again for a folder outside the folders Lambek may work in on a server' {
        $plan = New-LambekPlan 'liste les fichiers de C:\LambekLab sur tous les serveurs'

        $plan.Status | Should -Be 'NeedsInput'
        $plan.Steps[0].Questions | Should -Contain 'Sur LNX01, Lambek ne peut travailler que dans /srv/lambek-lab.'
    }

    It 'never touches a protected folder of a server' {
        $plan = New-LambekPlan 'delete the .log files in C:\LambekLab\keep on WIN01'

        $plan.Status | Should -Be 'NeedsInput'
        $plan.Steps[0].Questions | Should -Contain 'On WIN01, C:\LambekLab\keep is protected and Lambek never touches it.'
    }

    It 'asks which server when none is named, with the servers there are' {
        $plan = New-LambekPlan 'delete the .tmp files in C:\LambekLab on the server'

        $plan.Status | Should -Be 'NeedsInput'
        $plan.Steps[0].Questions | Should -Contain 'Which server? There are LNX01 and WIN01.'
    }

    It 'keeps the servers when a value of the plan is changed' {
        $plan = New-LambekPlan 'liste les fichiers de C:\LambekLab sur WIN01'
        $edited = Set-LambekPlanParameter -Plan $plan -Step 1 -Name Path -Value 'C:\LambekLab\logs'

        Get-TargetName $edited | Should -Be 'WIN01'
        $edited.PlanHash | Should -Not -Be (Set-LambekPlanParameter -Plan (New-LambekPlan 'liste les fichiers de C:\LambekLab') -Step 1 -Name Path -Value 'C:\LambekLab\logs').PlanHash
    }

    It 'reads a sentence that asks for nothing as it was written' {
        $plan = New-LambekPlan 'Est-ce que WIN01 est un serveur ?'

        Get-TargetName $plan | Should -HaveCount 0
    }

    It 'changes nothing without an inventory' {
        & $module { $script:Inventory.Path = Join-Path ([IO.Path]::GetTempPath()) 'no-such-servers.psd1' }
        try {
            $plan = New-LambekPlan 'supprime les fichiers .log dans C:\LambekLab sur WIN01'

            Get-TargetName $plan | Should -HaveCount 0
            $plan.Status | Should -Not -Be 'Ready'
        }
        finally {
            & $module { param($path) $script:Inventory.Path = $path } $inventory
        }
    }
}
