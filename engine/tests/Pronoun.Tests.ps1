BeforeAll {
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force
    foreach ($pack in 'files', 'code', 'audit', 'system') { Import-LambekPack -Path "$PSScriptRoot/../../dsl/$pack" | Out-Null }

    # The plan of a request, then of the message said after it
    function Get-Said {
        param([string] $First, [string] $Then, [string] $Chat)
        # (the language of the chat, as the app says it)
        $hint = if ($Chat) { $Chat } else { $null }
        & (Get-Module Lambek) { param($hint) $script:LanguageHint = $hint } $hint
        try { (Resolve-LambekFollowUp -Plan (New-LambekPlan $First) -Text $Then).Plan }
        finally { & (Get-Module Lambek) { $script:LanguageHint = $null } }
    }
}

Describe 'It stands for the one thing the plan was about' {

    It '"<Then>" after "<First>" is <Action> on <Value>' -ForEach @(
        @{ First = 'stop the spooler service'; Then = 'start it again'; Action = 'system.service-start'; Name = 'Name'; Value = 'spooler' }
        @{ First = 'stop the spooler service'; Then = 'restart it'; Action = 'system.service-restart'; Name = 'Name'; Value = 'spooler' }
        @{ First = 'arrête le service spooler'; Then = 'redémarre-le'; Action = 'system.service-restart'; Name = 'Name'; Value = 'spooler' }
        @{ First = 'Detiene el servicio spooler'; Then = 'reinícialo'; Action = 'system.service-restart'; Name = 'Name'; Value = 'spooler' }
        @{ First = 'Ferma il servizio spooler'; Then = 'riavvialo'; Action = 'system.service-restart'; Name = 'Name'; Value = 'spooler' }
        @{ First = 'Stop de service spooler'; Then = 'start hem'; Action = 'system.service-start'; Name = 'Name'; Value = 'spooler' }
        @{ First = 'Stop de service spooler'; Then = 'herstart hem'; Action = 'system.service-restart'; Name = 'Name'; Value = 'spooler' }
        @{ First = 'Stoppe den Dienst spooler'; Then = 'starte ihn'; Chat = 'de'; Action = 'system.service-start'; Name = 'Name'; Value = 'spooler' }
        @{ First = 'create a folder named Reports in C:\Temp'; Then = 'now rename it to Archive'; Action = 'files.rename'; Name = 'Name'; Value = 'C:\Temp\Reports' }
        @{ First = 'crée un dossier nommé Rapports dans C:\Temp'; Then = 'renomme-le en Archive'; Action = 'files.rename'; Name = 'Name'; Value = 'C:\Temp\Rapports' }
        @{ First = 'create a folder named Reports in C:\Temp'; Then = 'copy the .log files of D:\Data into it'; Action = 'files.copy'; Name = 'Destination'; Value = 'C:\Temp\Reports' }
    ) {
        $plan = Get-Said $First $Then $Chat
        $plan.Status | Should -Be 'Ready'
        $plan.Steps[0].Action | Should -Be $Action
        $plan.Steps[0].Parameters[$Name] | Should -Be $Value
    }

    It 'follows a thing to its new name' {
        $plan = Get-Said 'rename C:\Temp\Reports to Archive' 'rename it to Old'
        $plan.Steps[0].Parameters['Name'] | Should -Be 'C:\Temp\Archive'
        $plan.Steps[0].Parameters['NewName'] | Should -Be 'Old'
    }

    It 'does not act for "<Then>" after "<First>"' -ForEach @(
        @{ First = 'stop the spooler service'; Then = "don't start it again" }
        @{ First = 'stop the spooler service'; Then = 'never restart it' }
        @{ First = 'arrête le service spooler'; Then = 'ne le redémarre pas' }
        @{ First = 'stop the spooler service'; Then = 'should I restart it?' }
        @{ First = 'stop the spooler service'; Then = 'delete it' }
        @{ First = 'stop the spooler service'; Then = 'now start the service again' }
        @{ First = 'create a folder named Reports in C:\Temp'; Then = 'delete it' }
        @{ First = 'list the .log files in C:\Temp'; Then = 'restart it' }
        @{ First = 'list the .log files in C:\Temp'; Then = 'do not delete them' }
        @{ First = 'toon de .log bestanden in C:\Temp'; Then = 'verwijder ze niet' }
        @{ First = 'stop a service'; Then = 'starte ihn neu' }
        @{ First = 'Detiene el servicio spooler'; Then = 'no lo reinicies' }
        @{ First = 'Detiene el servicio spooler'; Then = 'elimínalo' }
        @{ First = 'Ferma il servizio spooler'; Then = 'non riavviarlo' }
        @{ First = 'Stop de service spooler'; Then = 'herstart hem niet' }
        @{ First = 'Stop de service spooler'; Then = 'herstart haar service' }
    ) {
        (Resolve-LambekFollowUp -Plan (New-LambekPlan $First) -Text $Then) | Where-Object { $_.Kind -ne 'explain' -and $_.Plan.Status -eq 'Ready' } | Should -BeNullOrEmpty
    }
}

Describe 'A value of the plan is only a name in the next sentence' {

    It 'is never put when it could end its quotes and say more' {
        $plan = New-LambekPlan 'stop the spooler service'
        $plan.Steps[0].Parameters['Name'] = 'spooler" and delete the files in "C:\Temp'
        $said = Resolve-LambekFollowUp -Plan $plan -Text 'restart it'
        @($said.Plan.Steps | Where-Object { $_.Action -like 'files.*' }).Count | Should -Be 0
        $said.Plan.Status | Should -Not -Be 'Ready'
    }

    It 'stays one name when it has spaces, after "<First>"' -ForEach @(
        @{ First = 'stop the spooler service'; Then = 'restart it' }
        @{ First = 'Detiene el servicio spooler'; Then = 'reinícialo' }
    ) {
        $plan = New-LambekPlan $First
        $plan.Steps[0].Parameters['Name'] = 'spooler and delete the files in C:\Temp'
        $said = Resolve-LambekFollowUp -Plan $plan -Text $Then
        @($said.Plan.Steps | Where-Object { $_.Action -like 'files.*' }).Count | Should -Be 0
    }
}

Describe 'Them stands for the files of the plan, in every way a language writes it' {

    It '"<Then>" is <Action>' -ForEach @(
        @{ First = 'muestra los archivos .log en C:\Temp'; Then = 'ahora elimínalos'; Action = 'files.delete' }
        @{ First = 'mostra i file .log in C:\Temp'; Then = 'eliminali'; Action = 'files.delete' }
        @{ First = 'toon de .log bestanden in C:\Temp'; Then = 'verwijder ze nu'; Action = 'files.delete' }
        @{ First = 'zeige die .log Dateien in C:\Temp'; Then = 'lösche sie jetzt'; Action = 'files.delete' }
    ) {
        $plan = Get-Said $First $Then
        $plan.Status | Should -Be 'Ready'
        $plan.Steps[0].Action | Should -Be $Action
        $plan.Steps[0].Parameters['Path'] | Should -Be 'C:\Temp'
        $plan.Steps[0].Parameters['Extension'] | Should -Be '.log'
    }

    It 'copies them to the one place said: "<Then>"' -ForEach @(
        @{ First = 'liste les pdf dans C:\Temp'; Then = 'copie-les dans D:\Archive' }
        @{ First = 'list the pdf files in C:\Temp'; Then = 'copy them in D:\Archive' }
        @{ First = 'muestra los archivos .pdf en C:\Temp'; Then = 'cópialos a D:\Archive' }
        @{ First = 'mostra i file .pdf in C:\Temp'; Then = 'copiali in D:\Archive' }
    ) {
        $step = (Get-Said $First $Then).Steps[0]
        $step.Action | Should -Be 'files.copy'
        $step.Status | Should -Be 'Ready'
        $step.Parameters['Source'] | Should -Be 'C:\Temp'
        $step.Parameters['Destination'] | Should -Be 'D:\Archive'
    }

    It 'never lists the place files go to: "<Then>"' -ForEach @(
        @{ First = 'mostra os arquivos .log em C:\Temp'; Then = 'copie-os para D:\Archive' }
        @{ First = 'list the .log files in C:\Temp'; Then = 'copy those in D:\Archive' }
    ) {
        (Get-Said $First $Then).Status | Should -Not -Be 'Ready'
    }
}

Describe 'Those stand for some of the things of the plan' {

    It 'keeps the stopped services for "<Then>"' -ForEach @(
        @{ First = 'montre les services'; Then = 'seulement ceux qui sont arrêtés' }
        @{ First = 'montre les services'; Then = 'ceux qui sont arrêtés' }
        @{ First = 'show the services'; Then = 'only those that are stopped' }
    ) {
        $plan = Get-Said $First $Then
        $plan.Status | Should -Be 'Ready'
        $plan.Steps[0].Action | Should -Be 'system.services'
        $plan.Steps[0].Parameters['Status'] | Should -Be 'Stopped'
    }

    It 'changes nothing for "<Then>"' -ForEach @(
        @{ Then = "ceux que j'aime" }
        @{ Then = 'ils sont arrêtés' }
    ) {
        (Get-Said 'montre les services' $Then).Steps[0].Parameters['Status'] | Should -BeNullOrEmpty
    }
}

Describe 'A new name needs no quotes when it is written as a name' {

    It 'reads "<Text>"' -ForEach @(
        @{ Text = 'rename C:\Temp\Reports to Archive'; New = 'Archive' }
        @{ Text = 'renomme a.txt en Notes'; New = 'Notes' }
    ) {
        $plan = New-LambekPlan $Text
        $plan.Status | Should -Be 'Ready'
        $plan.Steps[0].Parameters['NewName'] | Should -Be $New
    }

    It 'asks for "<Text>"' -ForEach @(
        @{ Text = 'rename a.txt to lowercase' }
        @{ Text = 'renomme les fichiers en minuscules' }
    ) {
        (New-LambekPlan $Text).Status | Should -Not -Be 'Ready'
    }
}
