BeforeAll {
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force
    foreach ($pack in 'files', 'code', 'audit') { Import-LambekPack -Path "$PSScriptRoot/../../dsl/$pack" | Out-Null }
}

Describe 'The nouns of an act, learned from UniMorph and WordNet' {

    It 'reads <Noun> in <Language> as the act of <Verb>' -ForEach @(
        @{ Language = 'es'; Noun = 'eliminacion'; Verb = 'eliminar' }
        @{ Language = 'de'; Noun = 'loschung'; Verb = 'löschen' }
        @{ Language = 'fr'; Noun = 'deplacement'; Verb = 'déplacer' }
        # (not said by Wiktionary, made the way English makes "creation" of "create")
        @{ Language = 'en'; Noun = 'deletion'; Verb = 'delete' }
        # (UniMorph has none for Italian and Dutch, and not this one for French: from the links of WordNet)
        @{ Language = 'it'; Noun = 'eliminazione'; Verb = 'eliminare' }
        @{ Language = 'it'; Noun = 'cancellazione'; Verb = 'cancellare' }
        @{ Language = 'nl'; Noun = 'verwijdering'; Verb = 'verwijderen' }
        @{ Language = 'fr'; Noun = 'suppression'; Verb = 'supprimer' }
    ) {
        InModuleScope Lambek -Parameters @{ L = $Language; N = $Noun } { Get-LambekDeverbal -Language $L -Word $N } | Should -Be $Verb
    }

    It 'knows none for a word that is no noun of a verb' {
        InModuleScope Lambek { Get-LambekDeverbal -Language 'nl' -Word 'bestanden' } | Should -BeNullOrEmpty
        InModuleScope Lambek { Get-LambekDeverbal -Language 'en' -Word 'files' } | Should -BeNullOrEmpty
    }
}

Describe 'What a verb does to the act said after it' {

    It 'reads <Word> in <Language> as one that <Force>' -ForEach @(
        @{ Language = 'en'; Word = 'force'; Force = 'Causes' }
        @{ Language = 'fr'; Word = 'effectue'; Force = 'Causes' }
        @{ Language = 'it'; Word = 'forza'; Force = 'Causes' }
        @{ Language = 'es'; Word = 'fuerza'; Force = 'Causes' }
        @{ Language = 'pt'; Word = 'força'; Force = 'Causes' }
        @{ Language = 'nl'; Word = 'forceer'; Force = 'Causes' }
        @{ Language = 'de'; Word = 'verhindere'; Force = 'Prevents' }
        @{ Language = 'en'; Word = 'avoid'; Force = 'Prevents' }
        @{ Language = 'fr'; Word = 'empêche'; Force = 'Prevents' }
        @{ Language = 'it'; Word = 'impedisci'; Force = 'Prevents' }
        @{ Language = 'nl'; Word = 'vermijd'; Force = 'Prevents' }
    ) {
        InModuleScope Lambek -Parameters @{ L = $Language; W = $Word } { Get-LambekVerbForce -Language $L -Word $W } | Should -Be $Force
    }

    It 'says nothing of <Word>, that neither causes nor prevents' -ForEach @(
        @{ Language = 'fr'; Word = 'annule' }, @{ Language = 'en'; Word = 'cancel' }, @{ Language = 'en'; Word = 'files' }, @{ Language = 'nl'; Word = 'annuleer' }
    ) {
        InModuleScope Lambek -Parameters @{ L = $Language; W = $Word } { Get-LambekVerbForce -Language $L -Word $W } | Should -BeNullOrEmpty
    }
}

Describe 'A request said with the noun of its action' {

    It 'proposes "<Proposed>" for "<Text>", and does nothing before a yes' -ForEach @(
        @{ Text = 'Force the deletion of read-only files'; Proposed = 'delete read-only files' }
        @{ Text = 'the deletion of the files in C:\Temp'; Proposed = 'delete the files in C:\Temp' }
        @{ Text = 'la eliminación de los archivos de C:\Temp'; Proposed = 'eliminar los archivos de C:\Temp' }
        @{ Text = 'Force la suppression des fichiers dans C:\Temp'; Proposed = 'supprimer les fichiers dans C:\Temp' }
        @{ Text = "force l'effacement des fichiers dans C:\Temp"; Proposed = 'effacer les fichiers dans C:\Temp' }
        @{ Text = "Forza l'eliminazione dei file in C:\Temp"; Proposed = 'eliminare i file in C:\Temp' }
        @{ Text = 'Força a eliminação dos arquivos em C:\Temp'; Proposed = 'eliminar os arquivos em C:\Temp' }
        # (a verb written as its noun)
        @{ Text = 'Lista solo archivos en el directorio actual'; Proposed = 'listar solo archivos en el directorio actual' }
        # (the verb after the thing, as these languages say it)
        @{ Text = 'Forceer de verwijdering van bestanden in C:\Temp'; Proposed = 'bestanden in C:\Temp verwijderen' }
        @{ Text = 'die Löschung der Dateien in C:\Temp'; Proposed = 'Dateien in C:\Temp löschen' }
        # (the verb itself, said as a noun)
        @{ Text = 'Forceer het verwijderen van alleen-lezen bestanden'; Proposed = 'alleen-lezen bestanden verwijderen' }
        # (and what must not be done is kept)
        @{ Text = "Forza l'eliminazione dei file in C:\Temp senza cancellare i log"; Proposed = 'eliminare i file in C:\Temp senza cancellare i log' }
    ) {
        $plan = New-LambekPlan -Text $Text
        $plan.Status | Should -Not -Be 'Ready'
        @($plan.Steps | Where-Object Action).Count | Should -Be 0
        $plan.Suggestion | Should -Be $Proposed
    }

    It 'proposes nothing when the noun is about no thing an action takes' {
        foreach ($text in 'The creation of the universe took billions of years', 'la création du monde') {
            $plan = New-LambekPlan -Text $text
            $plan.PSObject.Properties['Suggestion'] | Should -BeNullOrEmpty -Because $text
        }
    }
}

Describe 'The contrary of what is asked' {

    It 'never proposes to delete for "<Text>"' -ForEach @(
        @{ Text = 'do not force the deletion of the files in C:\Temp' }
        @{ Text = 'prevent the deletion of the files in C:\Temp' }
        @{ Text = 'cancel the deletion of the files in C:\Temp' }
        @{ Text = 'ne force pas la suppression des fichiers dans C:\Temp' }
        @{ Text = 'empêche la suppression des fichiers dans C:\Temp' }
        @{ Text = "impedisci l'eliminazione dei file in C:\Temp" }
        @{ Text = "vieta l'eliminazione dei file in C:\Temp" }
        @{ Text = 'evita la eliminación de los archivos de C:\Temp' }
        @{ Text = 'impede a eliminação dos ficheiros em C:\Temp' }
        @{ Text = 'vermijd de verwijdering van bestanden in C:\Temp' }
        @{ Text = 'verhindere die Löschung von Dateien in C:\Temp' }
        @{ Text = 'het verwijderen van bestanden duurt lang' }
    ) {
        $plan = New-LambekPlan -Text $Text
        $plan.Status | Should -Not -Be 'Ready'
        @($plan.Steps | Where-Object Action -EQ 'files.delete').Count | Should -Be 0
        if ($plan.PSObject.Properties['Suggestion']) {
            @((New-LambekPlan -Text $plan.Suggestion).Steps | Where-Object Action -EQ 'files.delete').Count | Should -Be 0 -Because $plan.Suggestion
        }
    }
}

Describe 'A proposed request in the app' {

    It 'sends the proposal with the plan, and reads a yes as the request proposed' {
        $audit = Join-Path $TestDrive 'audit.jsonl'
        function Send-Ask {
            param([string] $Text, [string] $Context)
            $params = @{ text = $Text; chat = 'proposal'; incognito = $true }
            if ($Context) { $params.context = $Context }
            $line = @{ id = 1; method = 'ask'; params = $params } | ConvertTo-Json -Compress -Depth 5
            InModuleScope Lambek -Parameters @{ Line = $line; Audit = $audit } { (Invoke-LambekHostRequest -Line $Line -AuditPath $Audit | ConvertFrom-Json).result }
        }
        $first = Send-Ask 'the deletion of the files in C:\Temp'
        $first.suggestion | Should -Be 'delete the files in C:\Temp'
        @($first.steps | Where-Object action).Count | Should -Be 0
        # (the app answers on the plan of the proposal, as it does on any plan)
        $yes = Send-Ask 'Yes' $first.id
        @($yes.steps | ForEach-Object action) | Should -Contain 'files.delete'
        $yes.suggestion | Should -BeNullOrEmpty
    }
}
