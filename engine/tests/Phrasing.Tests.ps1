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

    It 'reads an order in its own language, whatever was told before in another' {
        New-LambekPlan -Text 'Yo trabajo en Madrid' | Out-Null
        @((New-LambekPlan -Text 'Crie uma pasta').Steps | ForEach-Object Action) | Should -Contain 'files.create'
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

Describe 'A participle is the verb said after its noun, an adjective before it' {

    It 'asks about deleting for "Zeige keine Eingabeaufforderung ... geloescht werden sollen", and does nothing yet' {
        $steps = @((New-LambekPlan -Text 'Zeige keine Eingabeaufforderung wenn Dateien basierend auf einem globalen Platzhalter gelöscht werden sollen').Steps)
        @($steps | ForEach-Object Action) | Should -Be @('files.delete')
        @($steps | Where-Object Status -EQ 'Ready').Count | Should -Be 0
    }

    It 'restores for "<Text>", the participle before its noun' -ForEach @(
        @{ Text = 'stelle die gelöschten Dateien wieder her' }
        @{ Text = 'stelle die zuletzt gelöschten Dateien wieder her' }
        @{ Text = 'restaure les fichiers supprimés' }
    ) {
        $plan = New-LambekPlan -Text $Text
        @($plan.Steps | ForEach-Object Action) | Should -Be @('files.restore')
        $plan | ConvertTo-LambekAnswer | Should -Not -BeLike '*()*'
    }

    It 'reads "<Text>" as an order: its nouns, written with a capital, are things, not someone' -ForEach @(
        @{ Text = 'Die Dateien in C:\Temp löschen' }
        @{ Text = 'Alle Dateien in C:\Temp bitte löschen' }
    ) {
        @((New-LambekPlan -Text $Text).Steps | ForEach-Object Action) | Should -Be @('files.delete')
    }

    It 'never acts on "<Text>": it asks what was done' -ForEach @(
        @{ Text = 'which files were deleted?' }
        @{ Text = 'are the files in C:\Temp deleted?' }
        @{ Text = 'quels fichiers ont été supprimés ?' }
        @{ Text = 'welche Dateien wurden gelöscht?' }
    ) {
        @((New-LambekPlan -Text $Text).Steps | Where-Object { $_.Action }).Count | Should -Be 0
    }

    It 'asks about an order set in another frame in every language, never with an empty question' {
        foreach ($language in 'en', 'fr', 'de', 'es', 'it', 'nl', 'pt') {
            $question = InModuleScope Lambek -Parameters @{ Language = $language } { param($Language) (Get-LambekLexicon -Language $Language).FrameQuestion }
            $question | Should -BeLike '*{0}*' -Because $language
        }
    }
}

Describe 'A sentence opened by an order and its negation stays an order' {

    It 'asks about deleting for "<Text>", and does nothing yet' -ForEach @(
        @{ Text = 'Non chiedere conferma quando si eliminano file in base a un carattere jolly globale' }
        @{ Text = 'Vraag niet om bevestiging voor het verwijderen van bestanden gebaseerd op een globale wildcard' }
    ) {
        $steps = @((New-LambekPlan -Text $Text).Steps)
        @($steps | ForEach-Object Action) | Should -Contain 'files.delete'
        @($steps | Where-Object Status -EQ 'Ready').Count | Should -Be 0
    }

    It 'still hears "<Text>" as something told about someone' -ForEach @(
        @{ Text = 'Paul ne supprime pas les fichiers' }
        @{ Text = 'Paul löscht die Dateien nicht' }
    ) {
        @((New-LambekPlan -Text $Text).Steps | Where-Object { $_.Action }).Count | Should -Be 0
    }
}

Describe 'Showing a thing the packs do not know is not listing files' {

    It 'does nothing for "<Text>"' -ForEach @(
        @{ Text = 'Affiche la documentation de la commande originale' }
        @{ Text = 'Muestra los grupos a los que pertenece el usuario actual' }
        @{ Text = 'Toon de lokale DNS-cache' }
        @{ Text = 'Visualizza la documentazione del comando originale' }
    ) {
        @((New-LambekPlan -Text $Text).Steps | Where-Object { $_.Action }).Count | Should -Be 0
    }

    It 'still lists for "<Text>"' -ForEach @(
        @{ Text = 'affiche les fichiers de C:\Temp' }
        @{ Text = 'Busca archivos en un directorio específico' }
        @{ Text = 'toon de bestanden in C:\Temp' }
    ) {
        @((New-LambekPlan -Text $Text).Steps | ForEach-Object Action) | Should -Be @('files.list')
    }
}

Describe 'The thing the verb took decides the pack' {

    It 'reads "<Text>" with the pack of the thing its verb took' -ForEach @(
        @{ Text = 'Muestra los procesos en ejecución'; Action = 'system.processes' }
        @{ Text = 'Muestra todos los procesos en ejecución'; Action = 'system.processes' }
        @{ Text = 'kill notepad'; Action = 'system.process-stop' }
        @{ Text = 'create a file named rapport in C:\Temp'; Action = 'files.create' }
    ) {
        @((New-LambekPlan -Text $Text).Steps | ForEach-Object Action) | Should -Be @($Action)
    }

    It 'asks no files nor folder of "Muestra los procesos en ejecución", which only reads processes' {
        @((New-LambekPlan -Text 'Muestra los procesos en ejecución').Steps)[0].Status | Should -Be 'Ready'
    }
}

Describe 'A plan to create is said with what it creates, in every language' {

    It 'says "<Text>" without falling back on its values, in each language' -ForEach @(
        @{ Text = 'Create a directory' }
        @{ Text = 'Create a new file' }
        @{ Text = 'Crée un dossier dans C:\Temp' }
    ) {
        $step = @((New-LambekPlan -Text $Text).Steps | Where-Object Action)[0]
        foreach ($language in 'en', 'fr', 'de', 'es', 'it', 'nl', 'pt') {
            $said = InModuleScope Lambek -Parameters @{ Step = $step; Language = $language } {
                param($Step, $Language)
                Get-LambekStepSentence -Step $Step -Language $Language -Units (Get-LambekLexicon -Language $Language).Answer.Units
            }
            $said | Should -Not -BeLike '*(Kind*' -Because "$language says $said"
        }
    }
}

Describe 'Small words and values said back' {

    It 'takes no small word as the name of a process: "<Text>"' -ForEach @(
        @{ Text = 'stop the process for me' }
        @{ Text = 'Stop a process and wait' }
    ) {
        $step = @((New-LambekPlan -Text $Text).Steps | Where-Object Action)[0]
        $step.Action | Should -Be 'system.process-stop'
        $step.Parameters.Contains('Process') | Should -BeFalse
        $step.Status | Should -Not -Be 'Ready'
    }

    It 'says a plan whose sentence names the only log there is as it is, with no values after it' {
        New-LambekPlan -Text 'Display verbose warnings, messages, and statuses' | ConvertTo-LambekAnswer | Should -Not -BeLike '*(Log*'
    }
}

Describe 'A thing Lambek learned is no file is the one thing asked' {

    It 'asks only what "<Word>" means for "<Text>"' -ForEach @(
        @{ Text = 'Create a new package in a custom output directory'; Word = 'package' }
        @{ Text = 'Create an event in the log'; Word = 'event' }
        @{ Text = 'Crea un paquete nuevo en un directorio'; Word = 'paquete' }
    ) {
        $step = @((New-LambekPlan -Text $Text).Steps)[0]
        $step.Status | Should -Be 'NeedsInput'
        @($step.Questions).Count | Should -Be 1
        @($step.Questions)[0] | Should -BeLike "*$Word*"
    }

    It 'keeps "<Text>" an order on files: "<Word>" is what the command of the action says too' -ForEach @(
        @{ Text = 'List items in the current directory'; Word = 'items' }
        @{ Text = 'Lista elementos en el directorio actual'; Word = 'elementos' }
    ) {
        $step = @((New-LambekPlan -Text $Text).Steps)[0]
        $step.Action | Should -Be 'files.list'
        @($step.Questions) -join ' ' | Should -Not -BeLike "*$Word*"
    }

    It 'learned in every language that a file has a path more often than not' {
        InModuleScope Lambek {
            foreach ($pair in @(@('en', 'file'), @('fr', 'fichier'), @('de', 'datei'), @('es', 'archivo'), @('it', 'file'), @('nl', 'bestand'), @('pt', 'arquivo'))) {
                (Get-LambekThing -Language $pair[0] -Noun $pair[1]).Share | Should -BeGreaterThan 0.5 -Because $pair[0]
            }
        }
    }
}

Describe 'A participle after its noun only says where the files are' {

    It 'lists the files of the folder for "<Text>"' -ForEach @(
        @{ Text = 'show me all files listed in C:\LambekLab' }
        @{ Text = 'show me the files located in C:\LambekLab' }
        @{ Text = 'montre les fichiers listés dans C:\LambekLab' }
    ) {
        $step = @((New-LambekPlan -Text $Text).Steps)[0]
        $step.Action | Should -Be 'files.list'
        $step.Status | Should -Be 'Ready'
        $step.Parameters['Path'] | Should -Be 'C:\LambekLab'
    }

    It 'never deletes for "<Text>"' -ForEach @(
        @{ Text = 'delete the files listed' }
        @{ Text = 'delete the files listed below' }
        @{ Text = 'delete all files listed in the report' }
        @{ Text = 'delete the files listed in C:\Temp\names' }
        @{ Text = 'delete the files listed in C:\Temp\names.txt' }
        @{ Text = 'supprime les fichiers listés dans C:\Temp\noms' }
    ) {
        @((New-LambekPlan -Text $Text).Steps | Where-Object Status -EQ 'Ready').Count | Should -Be 0
    }

    It 'never drops a participle that says something else: "<Text>"' -ForEach @(
        @{ Text = 'show the files validated in C:\Temp' }
        @{ Text = 'Schreibe mir in Python ein Programm. Das Programm soll einen User in WordPress über die API erstellt.' }
    ) {
        $steps = @((New-LambekPlan -Text $Text).Steps)
        @($steps | Where-Object { $_.Action -in 'files.list', 'files.create' }).Count | Should -Be 0
    }

    It 'still reads "<Text>" as a question' -ForEach @(
        @{ Text = 'which files listed here are old?' }
        @{ Text = 'which files located in C:\Temp are big?' }
        @{ Text = 'quel est le trésor trouvé dans la grotte ?' }
    ) {
        $plan = New-LambekPlan -Text $Text
        @($plan.Steps | Where-Object { $_.Action }).Count | Should -Be 0
        @($plan.Steps)[0].Act | Should -Be 'Question'
    }
}

Describe 'An order that opens with its verb and names files is one, even when the router abstains' {

    It 'lists files for "<Text>"' -ForEach @(
        @{ Text = 'list all files' }
        @{ Text = 'list all the files' }
        @{ Text = 'list all folders' }
    ) {
        $step = @((New-LambekPlan -Text $Text).Steps)[0]
        $step.Action | Should -Be 'files.list'
        $step.Status | Should -Be 'Ready'
    }

    It 'lists nothing for "<Text>", which says more than it reads' -ForEach @(
        @{ Text = 'list all songs by Queen' }
        @{ Text = 'list all documents about cats' }
        @{ Text = 'list all books by Orwell' }
    ) {
        @((New-LambekPlan -Text $Text).Steps | Where-Object { $_.Action }).Count | Should -Be 0
    }

    It 'asks what an unknown name means for "<Text>"' -ForEach @(
        @{ Text = 'list all files on WIN01' }
        @{ Text = 'liste tous les fichiers sur WIN01' }
    ) {
        $step = @((New-LambekPlan -Text $Text).Steps)[0]
        $step.Status | Should -Be 'NeedsInput'
        @($step.Questions) -join ' ' | Should -BeLike '*win01*'
    }
}

Describe 'The user is lost' {

    BeforeEach { InModuleScope Lambek { Clear-LambekTold } }

    It 'says how to go on, and keeps nothing as told: "<Text>"' -ForEach @(
        @{ Text = 'je sais pas'; Reply = 'Pas de souci*' }
        @{ Text = 'je n''ai pas compris'; Reply = 'Pas de souci*' }
        @{ Text = 'pas compris'; Reply = 'Pas de souci*' }
        @{ Text = 'I don''t know'; Reply = 'No problem*' }
        @{ Text = 'I did not understand'; Reply = 'No problem*' }
        @{ Text = 'ich weiß es nicht'; Reply = 'Kein Problem*' }
        @{ Text = 'no entiendo'; Reply = 'No pasa nada*' }
        @{ Text = 'non lo so'; Reply = 'Nessun problema*' }
        @{ Text = 'ik begrijp het niet'; Reply = 'Geen probleem*' }
        @{ Text = 'não sei'; Reply = 'Não faz mal*' }
    ) {
        New-LambekPlan -Text $Text | ConvertTo-LambekAnswer | Should -BeLike $Reply
        InModuleScope Lambek { (Get-LambekTold).Count } | Should -Be 0
    }

    It 'still keeps what is told with a "not": "<Text>"' -ForEach @(
        @{ Text = 'je ne fume pas' }
        @{ Text = 'ma soeur ne sait pas' }
        @{ Text = 'I don''t know him' }
    ) {
        New-LambekPlan -Text $Text | Out-Null
        InModuleScope Lambek { (Get-LambekTold).Count } | Should -Be 1
    }

    It 'takes no agreement from a message that says not' {
        InModuleScope Lambek { Get-LambekTalk -Text 'pas cool' -Language 'fr' } | Should -BeNullOrEmpty
        InModuleScope Lambek { Get-LambekTalk -Text 'cool' -Language 'fr' } | Should -Not -BeNullOrEmpty
    }
}

Describe 'A noun said next to another' {

    BeforeEach { InModuleScope Lambek { Clear-LambekTold } }

    It 'keeps "<Told>", is a kind of its main noun only' -ForEach @(
        @{ Told = 'Tom is a taxi driver'; Yes = 'Is Tom a driver?'; Not = 'Is Tom a taxi?'; Start = 'Yes*' }
        @{ Told = 'Tom est un camion poubelle'; Yes = 'Tom est-il un camion ?'; Not = 'Tom est-il une poubelle ?'; Start = 'Oui*' }
    ) {
        New-LambekPlan -Text $Told | Out-Null
        InModuleScope Lambek { (Get-LambekTold).Count } | Should -Be 1
        New-LambekPlan -Text $Yes | ConvertTo-LambekAnswer | Should -BeLike $Start
        New-LambekPlan -Text $Not | ConvertTo-LambekAnswer | Should -Not -BeLike $Start
    }

    It 'keeps what a name is: "<Text>"' -ForEach @(
        @{ Text = 'WIN01 est mon serveur web'; Said = '*votre serveur web*' }
        @{ Text = 'WIN01 is a web server'; Said = '*WIN01 is a web server*' }
        @{ Text = 'my cat drinks milk'; Said = '*Your cat drinks milk*' }
    ) {
        New-LambekPlan -Text $Text | ConvertTo-LambekAnswer | Should -BeLike $Said
    }

    It 'takes a few nouns for nothing told: "<Text>"' -ForEach @(
        @{ Text = 'my car keys' }
        @{ Text = 'a web server room' }
    ) {
        New-LambekPlan -Text $Text | Out-Null
        InModuleScope Lambek { (Get-LambekTold).Count } | Should -Be 0
    }

    It 'says how someone is when it was told with what that one is' {
        New-LambekPlan -Text 'Minou est un chat noir' | Out-Null
        New-LambekPlan -Text 'Minou est-il noir ?' | ConvertTo-LambekAnswer | Should -BeLike 'Oui*'
        New-LambekPlan -Text 'Minou est-il blanc ?' | ConvertTo-LambekAnswer | Should -Not -BeLike 'Oui*'
    }
}

Describe 'Where things are, told with a folder' {

    BeforeEach { InModuleScope Lambek { Clear-LambekTold } }

    It 'keeps "<Told>" and answers with it' -ForEach @(
        @{ Told = 'mes photos sont dans D:\Photos'; Asked = 'où sont mes photos ?'; Said = '*D:\Photos*' }
        @{ Told = 'my backups are in E:\Saves'; Asked = 'where are my backups?'; Said = '*E:\Saves*' }
    ) {
        $plan = New-LambekPlan -Text $Told
        @($plan.Steps | Where-Object { $_.Action }).Count | Should -Be 0
        New-LambekPlan -Text $Asked | ConvertTo-LambekAnswer | Should -BeLike $Said
    }
}

Describe 'All the files, and how many' {

    It 'reads "<Text>" whole' -ForEach @(
        @{ Text = 'copie tous les fichiers de C:\A vers D:\B'; Action = 'files.copy' }
        @{ Text = 'copie tout les fichiers de C:\A vers D:\B'; Action = 'files.copy' }
        @{ Text = 'affiche tout les fichiers de C:\Temp'; Action = 'files.list' }
        @{ Text = 'supprime tout les fichiers .tmp de C:\Temp'; Action = 'files.delete' }
    ) {
        $plan = New-LambekPlan -Text $Text
        $plan.Status | Should -Be 'Ready'
        $plan.Steps[0].Action | Should -Be $Action
    }

    It 'lists the files for "<Text>"' -ForEach @(
        @{ Text = 'combien de fichiers dans C:\Temp ?' }
        @{ Text = 'combien y a-t-il de fichiers dans C:\Temp ?' }
        @{ Text = 'how many .log files are in C:\Temp?' }
        @{ Text = 'wie viele Dateien sind in C:\Temp?' }
        @{ Text = 'quanti file ci sono in C:\Temp?' }
        @{ Text = 'hoeveel bestanden staan in C:\Temp?' }
    ) {
        $plan = New-LambekPlan -Text $Text
        $plan.Status | Should -Be 'Ready'
        $plan.Steps[0].Action | Should -Be 'files.list'
        $plan.Steps[0].Parameters['Path'] | Should -Be 'C:\Temp'
        $plan.Original | Should -Be $Text
    }

    It 'never counts folders by their files' {
        (New-LambekPlan -Text 'how many folders in C:\Temp?').Status | Should -Not -Be 'Ready'
    }

    It 'says where a country is, asked in few words' {
        New-LambekPlan -Text 'où est la France ?' | ConvertTo-LambekAnswer | Should -BeLike 'La France se trouve en Europe*'
    }
}
