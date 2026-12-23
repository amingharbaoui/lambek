BeforeAll {
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force
    foreach ($pack in 'files', 'code', 'audit') { Import-LambekPack -Path "$PSScriptRoot/../../dsl/$pack" | Out-Null }
}

# Tournures of bench/phrasings.json that were read wrong, read right
Describe 'An order opened by its verb, in a language that leaves the subject out' {

    It 'reads "<Text>" as an order, never as something the user told of himself' -ForEach @(
        # ("crea" is also "creer" in the subjunctive, "yo crea", which the dictionary gives without saying so)
        @{ Text = 'Crea un directorio'; Action = 'files.create' }
        @{ Text = 'Crie uma pasta'; Action = 'files.create' }
    ) {
        $plan = New-LambekPlan -Text $Text
        @($plan.Steps | ForEach-Object Action) | Should -Contain $Action
    }

    It 'still keeps what the user tells of himself without saying "yo"' {
        New-LambekPlan -Text 'Trabajo en Madrid' | ConvertTo-LambekAnswer | Should -BeLike '*Yo trabajo en Madrid*'
    }
}

Describe 'A message that names files' {

    It 'is never thanked for as a feeling told: "<Text>"' -ForEach @(
        @{ Text = 'Lista solo directorios en el directorio actual' }
    ) {
        $answer = New-LambekPlan -Text $Text | ConvertTo-LambekAnswer
        $answer | Should -Not -BeLike '*Gracias por decírmelo*'
    }
}

Describe 'A word one pack says in English, known by every pack that knows that English word' {

    It 'writes a file for "<Text>", as for "write a file", not code' -ForEach @(
        @{ Text = 'Escribe un nuevo archivo de texto' }
        @{ Text = 'Schreibe eine Datei namens notas.txt in C:\Temp' }
        @{ Text = 'Scrivi un file chiamato note.txt in C:\Temp' }
    ) {
        @((New-LambekPlan -Text $Text).Steps | ForEach-Object Action) | Should -Be @('files.create')
    }

    It 'still writes code where code is asked' {
        @((New-LambekPlan -Text 'escribe una función en PowerShell').Steps | ForEach-Object Action) | Should -Contain 'code.generate'
    }

    It 'leaves nothing behind when a pack is read again' {
        $before = InModuleScope Lambek { @($script:Packs['files'].Actions | Where-Object { $_['Id'] -eq 'files.create' } | ForEach-Object { $_['Verbs'] }) }
        Import-LambekPack -Path "$PSScriptRoot/../../dsl/code" | Out-Null
        $after = InModuleScope Lambek { @($script:Packs['files'].Actions | Where-Object { $_['Id'] -eq 'files.create' } | ForEach-Object { $_['Verbs'] }) }
        $after | Should -Be $before
        $before | Should -Contain 'escribir'
    }
}

Describe 'The words of the system pack in a language it was not written in, learned where two sources agree' {

    BeforeAll { Import-LambekPack -Path "$PSScriptRoot/../../dsl/system" | Out-Null }

    It 'reads "<Text>" as <Action>' -ForEach @(
        @{ Text = 'muestra los servicios'; Action = 'system.services' }
        @{ Text = 'lista los procesos'; Action = 'system.processes' }
        @{ Text = 'zeige die Dienste'; Action = 'system.services' }
        @{ Text = 'mostra os serviços'; Action = 'system.services' }
    ) {
        @((New-LambekPlan -Text $Text).Steps | ForEach-Object Action) | Should -Contain $Action
    }

    It 'says where each learned file comes from' {
        foreach ($file in Get-ChildItem "$PSScriptRoot/../../dsl/system/languages" -Filter '*.json') {
            (Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json).Learned | Should -BeLike 'tools/Learn-LambekPackWords.ps1*' -Because $file.Name
        }
    }
}

Describe 'A verb said with a negation, or in the clause of another verb, is not the one asked about' {

    It 'asks about <Action> for "<Text>", and does nothing yet' -ForEach @(
        @{ Text = 'Mueve archivos en modo de simulación, mostrando archivos y directorios que podrían ser movidos sin ejecutarlos'; Action = 'files.move' }
        @{ Text = 'Do not prompt when deleting files based on a global wildcard'; Action = 'files.delete' }
    ) {
        $steps = @((New-LambekPlan -Text $Text).Steps)
        @($steps | ForEach-Object Action) | Should -Be @($Action)
        @($steps | Where-Object Status -EQ 'Ready').Count | Should -Be 0
    }

    It 'never deletes when told not to: "<Text>"' -ForEach @(
        @{ Text = 'ne supprime pas les fichiers, affiche-les' }
        @{ Text = "don't delete the files in C:\Temp, list them" }
        @{ Text = 'no borres los archivos de C:\Temp, muéstralos' }
    ) {
        $steps = @((New-LambekPlan -Text $Text).Steps)
        @($steps | Where-Object { $_.Action -eq 'files.delete' -or $_.Status -eq 'Ready' }).Count | Should -Be 0
        @($steps | ForEach-Object Action) | Should -Be @('files.list')
    }
}
