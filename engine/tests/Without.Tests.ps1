BeforeAll {
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force
    foreach ($pack in 'files', 'code', 'audit', 'system') { Import-LambekPack -Path "$PSScriptRoot/../../dsl/$pack" | Out-Null }

    # The plan left after each message of a conversation
    function Get-Talk {
        param([string[]] $Said)
        $plan = New-LambekPlan $Said[0]
        foreach ($text in @($Said | Select-Object -Skip 1)) { $plan = (Resolve-LambekFollowUp -Plan $plan -Text $text).Plan }
        $plan
    }
}

Describe 'The verb after "without" is never the order' {

    It 'only lists for "<Text>"' -ForEach @(
        @{ Text = 'list the files in C:\Temp without deleting them' }
        @{ Text = 'without deleting anything, list the files in C:\Temp' }
        @{ Text = 'could you list the files in C:\Temp without deleting them, thanks' }
        @{ Text = 'liste les fichiers de C:\Temp sans rien supprimer' }
        @{ Text = 'liste les fichiers de C:\Temp sans suprimer' }
        @{ Text = 'zeige die Dateien in C:\Temp ohne sie zu löschen' }
        @{ Text = 'toon de bestanden in C:\Temp zonder ze te verwijderen' }
        @{ Text = 'mostra i file in C:\Temp senza eliminarli' }
        @{ Text = 'mostra os ficheiros em C:\Temp sem os eliminar' }
    ) {
        $plan = New-LambekPlan $Text
        $plan.Status | Should -Be 'Ready'
        @($plan.Steps).Count | Should -Be 1
        $plan.Steps[0].Action | Should -Be 'files.list'
        $plan.Steps[0].Parameters['Path'] | Should -Be 'C:\Temp'
    }

    It 'plans nothing for "<Text>"' -ForEach @(
        @{ Text = 'Muestra información sin iniciar un servicio' }
        @{ Text = 'Instala sin crear un acceso directo en el escritorio' }
    ) {
        @((New-LambekPlan $Text).Steps | Where-Object { $_.Action }).Count | Should -Be 0
    }

    It 'asks, and never acts, for "<Text>"' -ForEach @(
        @{ Text = 'delete the .tmp files in C:\Temp without deleting the logs' }
        @{ Text = 'copie les fichiers de C:\Temp vers D:\B sans supprimer les originaux' }
        @{ Text = 'nettoie C:\Temp sans supprimer les logs' }
        @{ Text = 'range mes téléchargements sans supprimer de fichiers' }
        @{ Text = 'stop the spooler service without restarting it' }
        @{ Text = 'supprime les fichiers de C:\Temp sans demander' }
        @{ Text = 'liste les fichiers de C:\Temp sans faute' }
        @{ Text = 'liste les fichiers de C:\Temp sans' }
        @{ Text = 'liste les fichiers de C:\Temp sans les toucher' }
    ) {
        @((New-LambekPlan $Text).Steps | Where-Object { $_.Status -eq 'Ready' }).Count | Should -Be 0
    }

    It 'still leaves things out for "<Text>"' -ForEach @(
        @{ Text = 'montre les fichiers de C:\Temp sans les pdf' }
    ) {
        (New-LambekPlan $Text).Steps[0].Parameters['ExceptExtension'] | Should -Be '.pdf'
    }
}

Describe 'What stopped a request is not answered by a value' {

    It 'does nothing after: <Said>' -ForEach @(
        @{ Said = 'ne supprime pas les fichiers de C:\Temp', 'les pdf' }
        @{ Said = 'ne supprime pas les fichiers de C:\Temp', 'dans D:\Logs' }
        @{ Said = 'do not delete the files in C:\Temp', 'the pdf files' }
        @{ Said = 'lösche die Dateien in C:\Temp nicht', 'die pdf Dateien' }
        @{ Said = 'supprime peut-être les fichiers de C:\Temp', 'les pdf' }
        @{ Said = 'supprime les fichiers de C:\Temp seulement si la sauvegarde est vérifiée', 'dans D:\Logs' }
        @{ Said = 'supprime les fichiers de C:\Temp sans demander', 'dans D:\Logs' }
        @{ Said = 'copie les fichiers de C:\Temp vers D:\B sans les logs', 'seulement les pdf' }
        @{ Said = 'copie les fichiers de C:\Temp vers D:\B sans les logs', 'tous les pdf' }
        @{ Said = 'copie les fichiers de C:\Temp vers D:\B sans les logs', 'pas les pdf' }
    ) {
        (Get-Talk $Said).Status | Should -Not -Be 'Ready'
    }

    It 'leaves out what it is told to leave out: <Said>' -ForEach @(
        @{ Said = 'supprime les fichiers de C:\Temp sans supprimer les originaux', 'les pdf'; Left = '.pdf' }
        @{ Said = 'delete the files in C:\Temp without deleting the important ones', 'the pdf files'; Left = '.pdf' }
        @{ Said = 'copie les fichiers de C:\Temp vers D:\B sans les logs', '.log'; Left = '.log' }
    ) {
        $plan = Get-Talk $Said
        $plan.Steps[0].Parameters['ExceptExtension'] | Should -Be $Left
        $plan.Steps[0].Parameters['Extension'] | Should -BeNullOrEmpty
        $plan.Status | Should -Be 'Ready'
    }

    It 'keeps the question when the value is changed by hand' {
        $plan = Set-LambekPlanParameter -Plan (New-LambekPlan 'ne supprime pas les fichiers de C:\Temp') -Step 1 -Name Extension -Value '.tmp'
        $plan.Status | Should -Be 'NeedsInput'
        $plan.Steps[0].Script | Should -BeNullOrEmpty
    }
}
