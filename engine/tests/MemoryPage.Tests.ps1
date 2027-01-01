BeforeAll {
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force
    Import-LambekPack -Path "$PSScriptRoot/../../dsl/files" | Out-Null

    function Send-MemoryRequest {
        param([hashtable] $Params = @{}, [string] $Method = 'memory')

        $line = @{ id = 1; method = $Method; params = $Params } | ConvertTo-Json -Depth 5 -Compress
        $response = InModuleScope Lambek -Parameters @{ Line = $line; Audit = (Join-Path $TestDrive 'audit.jsonl') } {
            param($Line, $Audit)
            Invoke-LambekHostRequest -Line $Line -AuditPath $Audit | ConvertFrom-Json
        }
        if ($response.PSObject.Properties['error'] -and $response.error) { throw $response.error.message }
        return $response.result
    }
}

Describe 'The page of the memory' {

    BeforeEach {
        InModuleScope Lambek -Parameters @{ Folder = (Join-Path $TestDrive ([guid]::NewGuid().ToString())) } {
            param($Folder)
            $script:ToldPath = Join-Path $Folder 'told.jsonl'
            $script:LearnedPath = Join-Path $Folder 'words.json'
            $script:MemoryPath = Join-Path $Folder 'memory.jsonl'
            $script:HistoryPath = Join-Path $Folder 'history.jsonl'
            $script:ToldJournal = $null
            $script:LearnedWords = $null
            $script:Memory = $null
            $script:History = $null
            $script:HostState.Remove('Told')
        }
    }

    It 'shows nothing when nothing was told' {
        $page = Send-MemoryRequest
        $page.facts | Should -BeNullOrEmpty
        $page.words | Should -BeNullOrEmpty
        $page.requests | Should -Be 0
    }

    It 'shows what was told in a chat, and forgets it there too' {
        Send-MemoryRequest @{ text = 'ma soeur habite a Lyon'; chat = 'c1' } 'ask' | Out-Null
        Send-MemoryRequest @{ text = 'Rex est un chien'; chat = 'c1' } 'ask' | Out-Null
        $page = Send-MemoryRequest
        $page.facts.text | Should -Be 'Rex est un chien', 'ma soeur habite a Lyon'
        $page.facts[0].told | Should -Match '^\d{4}-\d\d-\d\d$'

        $page = Send-MemoryRequest @{ forget = $page.facts[0].id }
        $page.facts.text | Should -Be 'ma soeur habite a Lyon'
        (Send-MemoryRequest @{ text = 'est-ce que Rex est un chien ?'; chat = 'c1' } 'ask').answer | Should -Not -BeLike 'Oui*'
        (Send-MemoryRequest @{ text = 'ou habite ma soeur ?'; chat = 'c2' } 'ask').answer | Should -BeLike '*Lyon*'

        (Send-MemoryRequest @{ forgetAll = $true }).facts | Should -BeNullOrEmpty
        (Send-MemoryRequest @{ text = 'ou habite ma soeur ?'; chat = 'c1' } 'ask').answer | Should -Not -BeLike '*Lyon*'
    }

    It 'keeps what is written on the page, and only what tells something: <Text>' -ForEach @(
        @{ Text = 'mon chat s''appelle Felix'; Kept = $true }
        @{ Text = 'my sister lives in Ghent'; Kept = $true }
        @{ Text = 'ou habite ma soeur ?'; Kept = $false }
        @{ Text = 'delete the .log files in C:\Temp'; Kept = $false }
        @{ Text = 'blorp zork'; Kept = $false }
    ) {
        $page = Send-MemoryRequest @{ add = $Text }
        $page.kept | Should -Be $Kept
        @($page.facts).Count | Should -Be $(if ($Kept) { 1 } else { 0 })
    }

    It 'uses in a chat what was written on the page' {
        Send-MemoryRequest @{ add = 'my sister lives in Ghent' } | Out-Null
        (Send-MemoryRequest @{ text = 'where does my sister live ?'; chat = 'c3' } 'ask').answer | Should -BeLike '*Ghent*'
    }

    It 'shows a word taught, and unlearns it' {
        Add-LambekWord -Word 'blorper' -Meaning 'supprimer' -Language 'fr' | Out-Null
        $page = Send-MemoryRequest
        $page.words[0].word | Should -Be 'blorper'
        $page.words[0].means | Should -Be 'supprimer'
        (Send-MemoryRequest @{ word = 'blorper'; language = 'fr' }).words | Should -BeNullOrEmpty
    }

    It 'forgets everything at once' {
        Send-MemoryRequest @{ add = 'my sister lives in Ghent' } | Out-Null
        Add-LambekWord -Word 'blorper' -Meaning 'supprimer' -Language 'fr' | Out-Null
        $page = Send-MemoryRequest @{ reset = $true }
        $page.facts | Should -BeNullOrEmpty
        $page.words | Should -BeNullOrEmpty
        $page.requests | Should -Be 0
    }

    It 'forgets the requests run' {
        InModuleScope Lambek { [IO.Directory]::CreateDirectory((Split-Path $script:HistoryPath)) | Out-Null; Set-Content -LiteralPath $script:HistoryPath -Value '{}' }
        (Send-MemoryRequest @{ forgetRequests = $true }).requests | Should -Be 0
        InModuleScope Lambek { $script:HistoryPath } | Should -Not -Exist
    }

    Context 'when the user turns something off' {

        BeforeEach { InModuleScope Lambek -Parameters @{ Folder = (Join-Path $TestDrive ([guid]::NewGuid().ToString())) } { param($Folder) $script:SettingsPath = Join-Path $Folder 'settings.json' } }

        It 'has everything on until then' {
            $options = Send-MemoryRequest -Method 'settings'
            $options.online, $options.told, $options.requests | Should -Be $true, $true, $true
        }

        It 'keeps what is told for the conversation only, and what is written on the page all the same' {
            (Send-MemoryRequest @{ told = $false } 'settings').told | Should -BeFalse
            (Send-MemoryRequest @{ text = 'ma soeur habite a Lyon'; chat = 'o1' } 'ask').answer | Should -BeLike '*pour cette conversation seulement*'
            (Send-MemoryRequest @{ text = 'ou habite ma soeur ?'; chat = 'o1' } 'ask').answer | Should -BeLike '*Lyon*'
            (Send-MemoryRequest).facts | Should -BeNullOrEmpty
            (Send-MemoryRequest @{ text = 'ou habite ma soeur ?'; chat = 'o2' } 'ask').answer | Should -Not -BeLike '*Lyon*'
            (Send-MemoryRequest @{ add = 'my cat is called Felix' }).facts | Should -HaveCount 1
            (Send-MemoryRequest @{ told = $true } 'settings').told | Should -BeTrue
            (Send-MemoryRequest @{ text = 'Rex est un chien'; chat = 'o3' } 'ask') | Out-Null
            (Send-MemoryRequest).facts | Should -HaveCount 2
        }

        It 'writes the days in words, or in the figures chosen' -ForEach @(
            @{ Dates = 'words'; Told = '1er janvier 2027'; Today = 'vendredi 1 janvier 2027'; Born = '14 mars 1879'; Between = '12 mars 2027' }
            @{ Dates = 'dmy'; Told = '01/01/2027'; Today = 'vendredi 01/01/2027'; Born = '14/03/1879'; Between = '12/03/2027' }
            @{ Dates = 'mdy'; Told = '01/01/2027'; Today = 'vendredi 01/01/2027'; Born = '03/14/1879'; Between = '03/12/2027' }
            @{ Dates = 'iso'; Told = '2027-01-01'; Today = 'vendredi 2027-01-01'; Born = '1879-03-14'; Between = '2027-03-12' }
        ) {
            InModuleScope Lambek { $script:Now = [datetime] '2027-01-01 09:00' }
            try {
                (Send-MemoryRequest @{ dates = $Dates } 'settings').dates | Should -Be $Dates
                Send-MemoryRequest @{ add = 'ma femme s''appelle Marie' } | Out-Null
                (Send-MemoryRequest @{ text = 'comment s''appelle ma femme ?'; chat = "d-$Dates" } 'ask').answer | Should -BeLike "*Dit le $Told.*"
                (Send-MemoryRequest @{ text = 'quel jour sommes-nous ?' } 'ask').answer | Should -BeLike "*$Today*"
                (Send-MemoryRequest @{ text = 'combien de jours entre le 12 mars et le 3 octobre ?' } 'ask').answer | Should -BeLike "*$Between*"
                (Send-MemoryRequest @{ text = 'quand est né Albert Einstein ?' } 'ask').answer | Should -BeLike "*le $Born*"
            }
            finally { InModuleScope Lambek { $script:Now = $null } }
        }

        It 'keeps a way to write the days that it knows' {
            (Send-MemoryRequest @{ dates = 'blorp' } 'settings').dates | Should -Be 'words'
        }

        It 'writes the days as the computer does: <Culture>' -ForEach @(
            @{ Culture = 'fr-BE'; Pattern = 'dd-MM-yy|d/MM/yyyy|dd/MM/yyyy|d-MM-yyyy|dd-MM-yyyy' }
            @{ Culture = 'de-DE'; Pattern = 'dd.MM.yyyy' }
            @{ Culture = 'en-US'; Pattern = 'M/d/yyyy' }
        ) {
            $before = [cultureinfo]::CurrentCulture
            try {
                [cultureinfo]::CurrentCulture = [cultureinfo]::GetCultureInfo($Culture)
                $options = Send-MemoryRequest @{ dates = 'system' } 'settings'
                $options.dates | Should -Be 'system'
                $options.system | Should -BeIn ($Pattern -split '\|')
                InModuleScope Lambek { Format-LambekDay -Day ([datetime] '2027-12-31') -Language 'fr' } | Should -Be ([datetime] '2027-12-31').ToString('d', [cultureinfo]::CurrentCulture)
            }
            finally { [cultureinfo]::CurrentCulture = $before }
        }

        It 'remembers a request that ran only when it may' {
            $folder = New-Item -ItemType Directory -Path (Join-Path $TestDrive ([guid]::NewGuid().ToString()))
            $adapter = InModuleScope Lambek { Join-Path (Split-Path -Path $script:MemoryPath -Parent) 'proposer-adapter.json' }
            foreach ($on in $false, $true) {
                Send-MemoryRequest @{ requests = $on } 'settings' | Out-Null
                New-LambekPlan "list the .log files in $($folder.FullName)" | Invoke-LambekPlan -AuditPath (Join-Path $TestDrive 'run.jsonl') | Out-Null
                (Send-MemoryRequest).requests | Should -Be ([int] $on)
                InModuleScope Lambek { Test-Path -LiteralPath $script:HistoryPath } | Should -Be $on
                if (-not $on) { $adapter | Should -Not -Exist }
            }
        }
    }
}
