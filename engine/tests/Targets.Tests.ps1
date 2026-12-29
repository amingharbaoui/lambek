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

    It 'reads "<Text>" for its server' -ForEach @(
        @{ Text = 'show me all files listed in WIN01' }
        @{ Text = 'list all files on WIN01' }
    ) {
        $plan = New-LambekPlan $Text

        $plan.Steps[0].Action | Should -Be 'files.list'
        $plan.Status | Should -Be 'Ready'
        Get-TargetName $plan | Should -Be 'WIN01'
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
        $plan.Steps[0].Questions | Should -Contain 'Sur LNX01, quel dossier ? C:\LambekLab est un chemin Windows, et LNX01 est un serveur Linux.'
    }

    It 'never touches a protected folder of a server' {
        $plan = New-LambekPlan 'delete the .log files in C:\LambekLab\keep on WIN01'

        $plan.Status | Should -Be 'NeedsInput'
        $plan.Steps[0].Questions | Should -Contain 'On WIN01, which folder? C:\LambekLab\keep is protected there.'
        $plan.ServerScripts['WIN01'] | Should -BeNullOrEmpty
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

Describe 'Another machine, that no server of the inventory is' {

    It 'finds "<Said>" in <Language>, and the request without it' -ForEach @(
        @{ Language = 'en'; Text = 'list the files in C:\Temp on a remote machine'; Said = 'on a remote machine'; Rest = 'list the files in C:\Temp' }
        @{ Language = 'en'; Text = 'list the files on the remote computer'; Said = 'on the remote computer'; Rest = 'list the files' }
        @{ Language = 'en'; Text = 'list the files in a remote folder'; Said = 'in a remote folder'; Rest = 'list the files' }
        @{ Language = 'en'; Text = 'list the files on WIN99'; Said = 'on WIN99'; Rest = 'list the files' }
        @{ Language = 'fr'; Text = "liste les fichiers d'un autre ordinateur"; Said = "d'un autre ordinateur"; Rest = 'liste les fichiers' }
        @{ Language = 'es'; Text = 'muestra los archivos en una máquina remota'; Said = 'en una máquina remota'; Rest = 'muestra los archivos' }
        @{ Language = 'it'; Text = 'mostra i file sul computer remoto'; Said = 'sul computer remoto'; Rest = 'mostra i file' }
        @{ Language = 'nl'; Text = 'toon de bestanden op een externe computer'; Said = 'op een externe computer'; Rest = 'toon de bestanden' }
        @{ Language = 'nl'; Text = 'toon de bestanden op de externe computer'; Said = 'op de externe computer'; Rest = 'toon de bestanden' }
        @{ Language = 'nl'; Text = 'toon de bestanden op de andere computer'; Said = 'op de andere computer'; Rest = 'toon de bestanden' }
        @{ Language = 'de'; Text = 'zeige die Dateien auf einem anderen Rechner'; Said = 'auf einem anderen Rechner'; Rest = 'zeige die Dateien' }
        @{ Language = 'pt'; Text = 'mostre os ficheiros em outro computador'; Said = 'em outro computador'; Rest = 'mostre os ficheiros' }
    ) {
        $place = & $module { param($text) Find-LambekOtherMachine -Text $text } $Text
        $place.Said | Should -Be $Said
        $place.Rest | Should -Be $Rest
    }

    It 'stays on this machine: "<Text>"' -ForEach @(
        @{ Text = 'list the files on this computer' }
        @{ Text = 'list the files on my computer' }
        @{ Text = 'list the files on the computer' }
        @{ Text = 'list the files on the local machine' }
        @{ Text = 'list the files in another folder' }
        @{ Text = 'affiche les fichiers sur cette machine' }
        @{ Text = 'muestra los archivos en el equipo local' }
        @{ Text = 'toon de bestanden op deze computer' }
        @{ Text = 'toon de bestanden op de lokale computer' }
        @{ Text = 'zeige die Dateien auf diesem Computer' }
        @{ Text = 'convert the files to MP3' }
    ) {
        & $module { param($text) Find-LambekOtherMachine -Text $text } $Text | Should -BeNullOrEmpty
    }

    It 'asks which server, when there are some, and does nothing here' {
        $plan = New-LambekPlan 'list the files in C:\LambekLab on a remote machine'
        $plan.Status | Should -Be 'NeedsInput'
        $plan.Steps[0].Questions | Should -BeLike 'Which server?*LNX01*WIN01*'
        { Invoke-LambekPlan -Plan $plan -Simulate } | Should -Throw '*NeedsInput*'
    }

    It 'takes the server said in answer: "<Text>", then "<Then>"' -ForEach @(
        @{ Text = 'list the files in C:\LambekLab on a remote machine'; Then = 'WIN01' }
        @{ Text = 'list the files in C:\LambekLab on the server'; Then = 'on WIN01' }
        @{ Text = 'liste les fichiers de C:\LambekLab sur une autre machine'; Then = 'sur WIN01' }
    ) {
        $plan = (Resolve-LambekFollowUp -Plan (New-LambekPlan $Text) -Text $Then).Plan
        $plan.Status | Should -Be 'Ready'
        $plan.Steps[0].Action | Should -Be 'files.list'
        Get-TargetName $plan | Should -Be 'WIN01'
    }

    Context 'without an inventory' {
        BeforeAll { & $module { $script:Inventory.Path = Join-Path ([IO.Path]::GetTempPath()) 'no-such-servers.psd1' } }
        AfterAll { & $module { param($path) $script:Inventory.Path = $path } $inventory }

        It 'never does "<Text>" here by itself, and does once told yes' -ForEach @(
            @{ Text = 'list the files in C:\Temp on a remote machine'; Yes = 'yes'; Action = 'files.list' }
            @{ Text = 'supprime les fichiers .log dans C:\Temp sur une machine distante'; Yes = 'oui'; Action = 'files.delete' }
            @{ Text = 'delete the .log files in C:\Temp on WIN99'; Yes = 'yes'; Action = 'files.delete' }
        ) {
            $plan = New-LambekPlan $Text
            $plan.Status | Should -Be 'NeedsInput'
            @($plan.Steps[0].Questions).Count | Should -Be 1

            $here = (Resolve-LambekFollowUp -Plan $plan -Text $Yes).Plan
            $here.Status | Should -Be 'Ready'
            $here.Steps[0].Action | Should -Be $Action
            $here.Steps[0].Parameters['Path'] | Should -Be 'C:\Temp'
        }

        It 'keeps what is told of another machine' {
            (New-LambekPlan 'my sister works on another computer').Steps[0].Action | Should -BeNullOrEmpty
        }
    }
}

Describe 'Another folder, that the request does not name' {

    It 'asks which one, never lists the folder it is in: "<Text>"' -ForEach @(
        @{ Text = 'list the files in another folder'; Question = 'In which folder?' }
        @{ Text = 'list the files in the other folder'; Question = 'In which folder?' }
        @{ Text = 'lista los archivos en otra carpeta'; Question = '¿En qué carpeta?' }
        @{ Text = "elenca i file in un'altra cartella"; Question = 'In quale cartella?' }
        @{ Text = 'toon de bestanden in een andere map'; Question = 'In welke map?' }
        @{ Text = 'toon de bestanden in de andere map'; Question = 'In welke map?' }
        @{ Text = 'zeige die Dateien in einem anderen Ordner'; Question = 'In welchem Ordner?' }
        @{ Text = 'liste os ficheiros em outra pasta'; Question = 'Em que pasta?' }
    ) {
        $plan = New-LambekPlan $Text
        $plan.Status | Should -Be 'NeedsInput'
        $plan.Steps[0].Questions | Should -Be $Question

        $there = (Resolve-LambekFollowUp -Plan $plan -Text 'C:\Temp').Plan
        $there.Status | Should -Be 'Ready'
        $there.Steps[0].Action | Should -Be 'files.list'
        $there.Steps[0].Parameters['Path'] | Should -Be 'C:\Temp'
    }

    It 'asks nothing more for "<Text>"' -ForEach @(
        @{ Text = 'list the files in a folder' }
        @{ Text = 'list the files in this folder' }
        @{ Text = 'list the files in the same folder' }
        @{ Text = 'toon de bestanden in een map' }
    ) {
        (New-LambekPlan $Text).Status | Should -Be 'Ready'
    }
}

Describe 'Each server checked on its own' {

    BeforeAll {
        $edit = {
            param($Plan, $Server, $Value)
            & $module { param($plan, $server, $value) Set-LambekServerParameter -Plan $plan -Server $server -Step 1 -Name Path -Value $value } $Plan $Server $Value
        }
    }

    It 'asks only for the server whose system the folder is not of, and says why' {
        $plan = New-LambekPlan 'liste les fichiers de /srv/lambek-lab sur WIN01 et LNX01'

        $plan.Status | Should -Be 'NeedsInput'
        @($plan.ServerQuestions).Server | Should -Be @('WIN01')
        $plan | ConvertTo-LambekAnswer -Brief | Should -Be "Il me manque un détail. Sur WIN01, quel dossier ? /srv/lambek-lab est un chemin Linux, et WIN01 est un serveur Windows."
    }

    It 'keeps a folder said for one server for that server alone, and the others keep theirs' {
        $plan = & $edit (New-LambekPlan 'liste les fichiers de /srv/lambek-lab sur WIN01 et LNX01') 'WIN01' 'C:\LambekLab'

        $plan.Status | Should -Be 'Ready'
        $plan.ServerScripts['WIN01'][0].Script | Should -BeLike "*'C:\LambekLab'*"
        $plan.ServerScripts['LNX01'][0].Script | Should -BeLike "*'/srv/lambek-lab'*"
        $plan.Steps[0].Parameters['Path'] | Should -Be '/srv/lambek-lab'
    }

    It 'leaves a server out when told nothing there, and the plan stays one for its servers' {
        $asked = New-LambekPlan 'liste les fichiers de /srv/lambek-lab sur WIN01 et LNX01'
        $plan = & $edit $asked 'WIN01' ''

        $plan.Status | Should -Be 'Ready'
        $plan.Dropped | Should -Be @('WIN01')
        @($plan.ServerScripts.Keys) | Should -Be @('LNX01')
        Get-TargetName $plan | Should -Be @('LNX01', 'WIN01')
        $plan.PlanHash | Should -Not -Be (& $edit $asked 'WIN01' 'C:\LambekLab').PlanHash
    }

    It 'asks again when the folder said does not fit that server either' {
        $plan = & $edit (New-LambekPlan 'liste les fichiers de /srv/lambek-lab sur WIN01 et LNX01') 'WIN01' 'D:\Data'

        $plan.Status | Should -Be 'NeedsInput'
        $plan.Steps[0].Questions[0] | Should -Be 'Sur WIN01, quel dossier ? Lambek n''y travaille que dans C:\LambekLab.'
    }

    It 'asks one server after the other' {
        $plan = New-LambekPlan 'list the files in /tmp on all servers'

        @($plan.ServerQuestions).Server | Should -Be @('LNX01', 'WIN01')
        $plan.Steps[0].Questions[0] | Should -Be 'On LNX01, which folder? Lambek only works in /srv/lambek-lab there.'
        $next = & $edit $plan 'LNX01' '/srv/lambek-lab'
        @($next.ServerQuestions).Server | Should -Be @('WIN01')
        $next.Steps[0].Questions[0] | Should -Be 'On WIN01, which folder? /tmp is a Linux path, and WIN01 is a Windows server.'
        (& $edit $next 'WIN01' 'C:\LambekLab').Status | Should -Be 'Ready'
    }

    It 'offers the folders of that server, and nothing there as what Lambek takes when skipped' {
        $plan = New-LambekPlan 'liste les fichiers de /srv/lambek-lab sur WIN01 et LNX01'
        $converted = & $module { param($plan) ConvertTo-LambekHostPlan -Id 'x' -Plan $plan } $plan
        $offers = @($converted.steps[0].offers)

        $offers.label | Should -Be @('C:\LambekLab', 'Ne rien faire sur WIN01')
        $offers.server | Should -Be @('WIN01', 'WIN01')
        $offers.name | Should -Be @('Path', 'Path')
        $offers.default | Should -Be @($false, $true)
    }

    It 'asks again for a name alone, and never guesses where it is on the server' {
        $plan = & $edit (New-LambekPlan 'liste les fichiers de /srv/lambek-lab sur WIN01 et LNX01') 'WIN01' 'jsp'

        $plan.Status | Should -Be 'NeedsInput'
        $plan.Steps[0].Questions[0] | Should -Be 'Sur WIN01, quel dossier ? « jsp » n''est pas un chemin complet ; il en faut un comme C:\LambekLab.'
        $plan.ServerScripts['WIN01'] | Should -BeNullOrEmpty
    }

    It 'refuses a folder that climbs out with ..' {
        $plan = & $edit (New-LambekPlan 'liste les fichiers de /srv/lambek-lab sur WIN01 et LNX01') 'WIN01' 'C:\LambekLab\..\Windows'

        $plan.Status | Should -Be 'NeedsInput'
        $plan.Steps[0].Questions[0] | Should -BeLike '*remonte avec « .. », ce que Lambek refuse.'
    }

    It 'takes C:/ for C:\ on a Windows server' {
        $plan = New-LambekPlan 'liste les fichiers de C:/LambekLab sur WIN01'

        $plan.Status | Should -Be 'Ready'
        $plan.ServerScripts['WIN01'][0].Script | Should -BeLike "*'C:\LambekLab'*"
    }

    It 'asks about a server name written wrong, and yes sends the request written right' {
        $plan = New-LambekPlan 'liste les fichiers de /srv/lambek-lab sur LNX1'
        $converted = & $module { param($plan) ConvertTo-LambekHostPlan -Id 'x' -Plan $plan } $plan
        $offer = @($converted.steps[0].offers)[0]

        $plan.Status | Should -Be 'NeedsInput'
        $plan | ConvertTo-LambekAnswer -Brief | Should -BeLike '*Je ne connais aucun serveur « LNX1 ». Vouliez-vous dire LNX01 ?'
        $offer.label | Should -Be 'Oui, LNX01'
        $offer.say | Should -Be 'liste les fichiers de /srv/lambek-lab sur LNX01'
        $offer.send | Should -BeTrue
        $offer.default | Should -BeTrue
        (New-LambekPlan 'list the files in /srv/lambek-lab on lnx01').Status | Should -Be 'Ready'
    }

    It 'takes the only folder of a server when none is said, and says so' {
        $plan = New-LambekPlan 'supprime les fichiers .log sur LNX01'

        $plan.Status | Should -Be 'Ready'
        $plan.ServerScripts['LNX01'][0].Script | Should -BeLike "*-LiteralPath '/srv/lambek-lab'*"
        $plan | ConvertTo-LambekAnswer -Brief | Should -Be 'Sur LNX01, dans /srv/lambek-lab, le seul dossier où Lambek travaille là-bas.'
    }

    It 'never lists where the endpoint runs when no folder is said' {
        $plan = New-LambekPlan 'list the files on all servers'

        foreach ($name in 'LNX01', 'WIN01') { $plan.ServerScripts[$name][0].Script | Should -BeLike '*-LiteralPath *' }
    }

    It 'keeps what was said for each server when the plan is changed afterwards' {
        $plan = & $edit (New-LambekPlan 'liste les fichiers de /srv/lambek-lab sur WIN01 et LNX01') 'WIN01' 'C:\LambekLab'
        $changed = Set-LambekPlanParameter -Plan $plan -Step 1 -Name Extension -Value '.log'

        $changed.Status | Should -Be 'Ready'
        $changed.ServerScripts['WIN01'][0].Script | Should -BeLike "*'C:\LambekLab'*"
    }
}
