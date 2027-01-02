# Questions about what runs on a machine are shown, as the order that shows it would be; a question about anything else
# is left alone. And the thread of a conversation: a question that leans on the one before, the small words of a chat

BeforeAll {
    $script:before = $env:LAMBEK_DATA
    $env:LAMBEK_DATA = Join-Path $TestDrive 'data'
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force
    foreach ($name in 'files', 'code', 'audit', 'system') { Import-LambekPack -Path "$PSScriptRoot/../../dsl/$name" | Out-Null }
    $module = Get-Module Lambek
}

AfterAll { $env:LAMBEK_DATA = $script:before }

Describe 'A question about the system' {
    It 'is shown: <Text>' -ForEach @(
        @{ Text = 'quels services tournent ?'; Action = 'system.services'; Values = 'Status=Running' }
        @{ Text = 'which services are running?'; Action = 'system.services'; Values = 'Status=Running' }
        @{ Text = 'welke services draaien er?'; Action = 'system.services'; Values = 'Status=Running' }
        @{ Text = 'welche Dienste laufen?'; Action = 'system.services'; Values = 'Status=Running' }
        @{ Text = 'quali servizi funzionano?'; Action = 'system.services'; Values = 'Status=Running' }
        @{ Text = 'combien de services sont arrêtés ?'; Action = 'system.services'; Values = 'Status=Stopped' }
        @{ Text = 'est-ce que nginx tourne ?'; Action = 'system.services'; Values = 'Name=nginx' }
        @{ Text = 'is the nginx service running?'; Action = 'system.services'; Values = 'Name=nginx' }
        @{ Text = 'combien de place il reste sur mon disque ?'; Action = 'system.disk'; Values = '' }
        @{ Text = 'hoeveel schijfruimte is er over?'; Action = 'system.disk'; Values = '' }
        @{ Text = 'quels processus utilisent le plus de mémoire ?'; Action = 'system.processes'; Values = 'Order=memory' }
        @{ Text = 'y a-t-il des erreurs dans le journal système ?'; Action = 'system.log'; Values = 'Level=Error;Log=system' }
    ) {
        $plan = New-LambekPlan $Text
        $plan.Status | Should -Be 'Ready'
        $plan.Steps[0].Action | Should -Be $Action
        (@($plan.Steps[0].Parameters.Keys | Sort-Object | ForEach-Object { "$_=$($plan.Steps[0].Parameters[$_])" }) -join ';') | Should -Be $Values
    }

    It 'is not read in anything else: <Text>' -ForEach @(
        @{ Text = 'est-ce que Rex marche ?' }
        @{ Text = 'est-ce que le train marche ?' }
        @{ Text = 'quelle est la distance ?' }
        @{ Text = 'quel est le service public le plus cher ?' }
        @{ Text = 'quels services ne tournent pas ?' }
        @{ Text = 'qui tourne le film ?' }
    ) {
        @((New-LambekPlan $Text).Steps | Where-Object Action) | Should -HaveCount 0
    }
}

Describe 'The servers of the user' {
    BeforeAll {
        $saved = & $module { $script:Inventory.Path }
        $inventory = Join-Path $TestDrive 'servers.psd1'
        Set-Content -LiteralPath $inventory -Value "@{ WEB01 = @{ Address = 'web01.lab'; Transport = 'SSH'; Roots = '/srv/web' }; WEB02 = @{ Address = 'web02.lab'; Transport = 'SSH'; Roots = '/srv/web' } }"
    }
    AfterAll { & $module { param($path) $script:Inventory.Path = $path } $saved }

    It 'are said by their names: <Text>' -ForEach @(
        @{ Text = 'quels sont mes serveurs ?'; Reply = 'Serveurs : WEB01 et WEB02.' }
        @{ Text = 'which servers do I have?'; Reply = 'Servers: WEB01 and WEB02.' }
        @{ Text = 'welke servers heb ik?'; Reply = 'Servers: WEB01 en WEB02.' }
    ) {
        & $module { param($path) $script:Inventory.Path = $path } $inventory
        (New-LambekPlan $Text).Reply | Should -Be $Reply
    }

    It 'are none when there are none, said so' {
        & $module { param($path) $script:Inventory.Path = $path } (Join-Path $TestDrive 'none.psd1')
        (New-LambekPlan 'quels sont mes serveurs ?').Reply | Should -BeLike 'Aucun serveur*'
    }

    It 'get a folder made in the one folder Lambek may work in there' {
        & $module { param($path) $script:Inventory.Path = $path } $inventory
        $plan = New-LambekPlan 'crée un dossier archives sur WEB01'
        $plan.Status | Should -Be 'Ready'
        $plan.ServerScripts['WEB01'][0].Script | Should -BeLike "*'/srv/web'*'archives'*"
    }
}

Describe 'The thread of a conversation' {
    It 'finds who or what is meant: <Text>' -ForEach @(
        @{ Before = "c'est qui Einstein ?"; Id = 'Q937'; Text = 'il est mort quand ?'; Reply = 'Albert Einstein est mort le 18*1955*' }
        @{ Before = "c'est qui Einstein ?"; Id = 'Q937'; Text = 'il est né où ?'; Reply = 'Albert Einstein est né à Ulm*' }
        @{ Before = "c'est qui Einstein ?"; Id = 'Q937'; Text = 'quel âge avait-il ?'; Reply = 'Albert Einstein est mort à 76 ans*' }
        @{ Before = 'quelle est la capitale de la Belgique ?'; Id = 'Q31'; Text = "et de l'Italie ?"; Reply = "La capitale de l'Italie est Rome*" }
    ) {
        & $module { param($text, $id) $script:LastWorld = [pscustomobject]@{ Text = $text; Language = 'fr'; Ids = @($id); Leaned = $false } } $Before $Id
        try { (New-LambekPlan $Text).Reply | Should -BeLike $Reply }
        finally { & $module { $script:LastWorld = $null } }
    }

    It 'never takes a woman for "il"' {
        & $module { $script:LastWorld = [pscustomobject]@{ Text = "c'est qui Marie Curie ?"; Language = 'fr'; Ids = @('Q7186'); Leaned = $false } }
        try { (New-LambekPlan 'il est mort quand ?').PSObject.Properties['Reply'] | Should -BeNullOrEmpty }
        finally { & $module { $script:LastWorld = $null } }
    }

    It 'says a city without an article: <Text>' -ForEach @(
        @{ Text = "combien d'habitants a Paris ?"; Reply = 'La population de Paris est*' }
        @{ Text = "combien d'habitants a Le Havre ?"; Reply = 'La population du Havre est*' }
        @{ Text = "combien d'habitants a la France ?"; Reply = 'La population de la France est*' }
    ) {
        (New-LambekPlan $Text).Reply | Should -BeLike $Reply
    }
}

Describe 'The small words of a chat' {
    It 'are answered as what they are: <Text>' -ForEach @(
        @{ Text = 'non merci'; Language = 'fr'; Kind = 'Cancel' }
        @{ Text = 'laisse tomber'; Language = 'fr'; Kind = 'Cancel' }
        @{ Text = 'laat maar'; Language = 'nl'; Kind = 'Cancel' }
        @{ Text = 'bonne année !'; Language = 'fr'; Kind = 'Wishes' }
        @{ Text = 'mdr'; Language = 'fr'; Kind = 'Laugh' }
    ) {
        $said = & $module { param($text, $language) Get-LambekTalk -Text $text -Language $language } $Text $Language
        $answers = & $module { param($language, $kind) (Get-LambekLexicon -Language $language).Talk[$kind].Reply } $Language $Kind
        $said | Should -Not -BeNullOrEmpty
        "$said" -replace '\s', '' | Should -BeIn @($answers | ForEach-Object { "$_" -replace '\s', '' })
    }
}
