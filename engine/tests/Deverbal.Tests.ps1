BeforeAll {
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force
    foreach ($pack in 'files', 'code', 'audit') { Import-LambekPack -Path "$PSScriptRoot/../../dsl/$pack" | Out-Null }
}

Describe 'The nouns of an act, learned from UniMorph' {

    It 'reads <Noun> in <Language> as the act of <Verb>' -ForEach @(
        @{ Language = 'es'; Noun = 'eliminacion'; Verb = 'eliminar' }
        @{ Language = 'de'; Noun = 'loschung'; Verb = 'löschen' }
        @{ Language = 'fr'; Noun = 'deplacement'; Verb = 'déplacer' }
        # (not said by Wiktionary, made the way English makes "creation" of "create")
        @{ Language = 'en'; Noun = 'deletion'; Verb = 'delete' }
    ) {
        InModuleScope Lambek -Parameters @{ L = $Language; N = $Noun } { Get-LambekDeverbal -Language $L -Word $N } | Should -Be $Verb
    }

    It 'knows none in a language UniMorph has no derivations for, nor for a word that is no noun of a verb' {
        InModuleScope Lambek { Get-LambekDeverbal -Language 'nl' -Word 'verwijdering' } | Should -BeNullOrEmpty
        InModuleScope Lambek { Get-LambekDeverbal -Language 'en' -Word 'files' } | Should -BeNullOrEmpty
    }
}

Describe 'A request said with the noun of its action' {

    It 'proposes "<Proposed>" for "<Text>", and does nothing before a yes' -ForEach @(
        @{ Text = 'Force the deletion of read-only files'; Proposed = 'delete read-only files' }
        @{ Text = 'the deletion of the files in C:\Temp'; Proposed = 'delete the files in C:\Temp' }
        @{ Text = 'la eliminación de los archivos de C:\Temp'; Proposed = 'eliminar los archivos de C:\Temp' }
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
