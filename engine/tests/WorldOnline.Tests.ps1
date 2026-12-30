BeforeAll {
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force
    Import-LambekPack -Path "$PSScriptRoot/../../dsl/files" | Out-Null
    $env:LAMBEK_OFFLINE = '1'

    function Get-WorldReply {
        param([string] $Text, [string] $Language)
        InModuleScope Lambek -Parameters @{ Text = $Text; Language = $Language } {
            $world = Resolve-LambekWorldQuestion -Text $Text -Language $Language
            if ($world) { $world.Reply } else { $null }
        }
    }
}

AfterAll {
    InModuleScope Lambek { $script:WorldCache = $null }
}

Describe 'A question about the world in any language' {

    It 'reads the property by the name Wikidata gives it in the language of the question' {
        Get-WorldReply -Text 'Wer ist der Regisseur von Inception?' -Language 'de' | Should -Match '^Christopher Nolan\.'
        Get-WorldReply -Text '¿Cuál es la capital de Francia?' -Language 'es' | Should -Match '^París\.'
    }

    It 'says where the fact comes from, under the answer' {
        Get-WorldReply -Text 'Wer ist der Regisseur von Inception?' -Language 'de' | Should -Match '\n- Inception -> Regisseur -> Christopher Nolan \(Wikidata'
    }

    It 'says nothing of what it does not read yet: a count, a rank, yes or no' {
        Get-WorldReply -Text 'Quantos anos tinha Ulysses S. Grant quando morreu?' -Language 'pt' | Should -BeNullOrEmpty
        Get-WorldReply -Text 'Quel est le nom du deuxième volet de la série de jeux Metroid ?' -Language 'fr' | Should -BeNullOrEmpty
        Get-WorldReply -Text 'Une série télé a-t-elle été créée pour The Witcher ?' -Language 'fr' | Should -BeNullOrEmpty
    }

    It 'says nothing of a question that asks more of the thing: a where, another noun, another verb' {
        Get-WorldReply -Text 'De onde é o diretor de Inception?' -Language 'pt' | Should -BeNullOrEmpty
        Get-WorldReply -Text 'when did the director of Jaws die?' -Language 'en' | Should -BeNullOrEmpty
    }

    It 'answers what the user said from what they said, never from Wikidata' {
        try {
            New-LambekPlan 'Paul est le frère de Julie' | ConvertTo-LambekAnswer | Out-Null
            $answer = New-LambekPlan 'qui est le frère de Julie ?' | ConvertTo-LambekAnswer
            $answer | Should -Match 'Paul est le frère de Julie'
            $answer | Should -Not -Match 'Wikidata'
        }
        finally {
            InModuleScope Lambek { (Get-LambekTold).Clear() }
        }
    }

    It 'gives a sister to who asks for one, and never to who asks for a brother: <Language>' -ForEach @(
        @{ Language = 'en'; Sister = "Who is Serena Williams' sister?"; Brother = "Who is Serena Williams' brother?" }
        @{ Language = 'fr'; Sister = 'Qui est la sœur de Serena Williams ?'; Brother = 'Qui est le frère de Serena Williams ?' }
        @{ Language = 'es'; Sister = '¿Quién es la hermana de Serena Williams?'; Brother = '¿Quién es el hermano de Serena Williams?' }
        @{ Language = 'nl'; Sister = 'Wie is de zus van Serena Williams?'; Brother = 'Wie is de broer van Serena Williams?' }
        @{ Language = 'de'; Sister = 'Wer ist die Schwester von Serena Williams?'; Brother = 'Wer ist der Bruder von Serena Williams?' }
        @{ Language = 'it'; Sister = 'Chi è la sorella di Serena Williams?'; Brother = 'Chi è il fratello di Serena Williams?' }
        @{ Language = 'pt'; Sister = 'Quem é a irmã de Serena Williams?'; Brother = 'Quem é o irmão de Serena Williams?' }
    ) {
        Get-WorldReply -Text $Sister -Language $Language | Should -Match '^Venus Williams\.'
        Get-WorldReply -Text $Brother -Language $Language | Should -BeNullOrEmpty
    }

    It 'says nothing of a person whose first name it does not know, nor of the only one it knows of many' {
        Get-WorldReply -Text "What is Yuriko Yamamoto's profession?" -Language 'en' | Should -BeNullOrEmpty
        Get-WorldReply -Text "What is yuriko yamamoto's profession?" -Language 'en' | Should -BeNullOrEmpty
        Get-WorldReply -Text 'what is the occupation of mine mutlu' -Language 'en' | Should -BeNullOrEmpty
        Get-WorldReply -Text 'What is the occupation of Halil Mutlu?' -Language 'en' | Should -Match '^Weightlifter\.'
        Get-WorldReply -Text 'Who was born in Crete?' -Language 'en' | Should -BeNullOrEmpty
        Get-WorldReply -Text 'What is Ottawa the capital of?' -Language 'en' | Should -Match '^Canada\.'
    }

    It 'gives no husband for a wife' {
        Get-WorldReply -Text 'Who is the wife of Barack Obama?' -Language 'en' | Should -Match '^Michelle Obama\.'
        Get-WorldReply -Text 'Who is the wife of Michelle Obama?' -Language 'en' | Should -BeNullOrEmpty
        Get-WorldReply -Text 'Who is the spouse of Michelle Obama?' -Language 'en' | Should -Match '^Barack Obama\.'
    }

    It 'says nothing of a thing it does not know when Wikidata may not be asked' {
        Get-WorldReply -Text 'Who is the director of Zorglubbia Flux?' -Language 'en' | Should -BeNullOrEmpty
    }
}

Describe 'Asking Wikidata itself' {

    It 'looks up Wikidata by itself until the user turns it off' {
        InModuleScope Lambek {
            $saved = $env:LAMBEK_OFFLINE
            $kept = $script:SettingsPath
            try {
                $env:LAMBEK_OFFLINE = $null
                $script:SettingsPath = Join-Path ([IO.Path]::GetTempPath()) "lambek-settings-$PID-none.json"
                Remove-Item -LiteralPath $script:SettingsPath -ErrorAction SilentlyContinue
                Test-LambekWorldOnline | Should -BeTrue
                Save-LambekSetting -Name 'Online' -Value $false
                Test-LambekWorldOnline | Should -BeFalse
                Remove-Item -LiteralPath $script:SettingsPath -ErrorAction SilentlyContinue
            }
            finally {
                $env:LAMBEK_OFFLINE = $saved
                $script:SettingsPath = $kept
            }
        }
    }

    It 'never asks when LAMBEK_OFFLINE is set, when the switch is off, or during a bench' {
        InModuleScope Lambek {
            Test-LambekWorldOnline | Should -BeFalse
            $saved = $env:LAMBEK_OFFLINE
            try {
                $env:LAMBEK_OFFLINE = $null
                Save-LambekSetting -Name 'Online' -Value $false
                Test-LambekWorldOnline | Should -BeFalse
                Save-LambekSetting -Name 'Online' -Value $true
                $script:WorldCache = Join-Path ([IO.Path]::GetTempPath()) "lambek-world-$PID"
                Test-LambekWorldOnline | Should -BeFalse
            }
            finally {
                $env:LAMBEK_OFFLINE = $saved
                $script:WorldCache = $null
            }
        }
    }

    It 'reads a bench''s frozen answers: the id of the thing only, the best rank, a date as far as its precision goes' {
        InModuleScope Lambek {
            $folder = Join-Path ([IO.Path]::GetTempPath()) "lambek-world-$PID"
            New-Item -ItemType Directory -Path $folder -Force | Out-Null
            $script:WorldCache = $folder
            try {
                $keep = {
                    param([string] $Text, [object] $Answer)
                    $hash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($Text))).Substring(0, 24).ToLowerInvariant()
                    $record = [ordered]@{ Day = '2026-12-09'; Query = $Text; Answer = $Answer }
                    [IO.File]::WriteAllText((Join-Path $folder "$hash.json"), (ConvertTo-Json -InputObject $record -Depth 30))
                }
                & $keep 'action=wbgetentities&ids=Q34836&props=labels%7Cclaims&languages=pt%7Cmul%7Cen%7Cfr' ([ordered]@{
                        entities = [ordered]@{
                            Q34836 = [ordered]@{
                                id     = 'Q34836'
                                labels = [ordered]@{ pt = [ordered]@{ value = 'Ulysses S. Grant' } }
                                claims = [ordered]@{
                                    P570 = @(
                                        [ordered]@{ rank = 'normal'; mainsnak = [ordered]@{ snaktype = 'value'; datavalue = [ordered]@{ type = 'time'; value = [ordered]@{ time = '+1885-07-23T00:00:00Z'; precision = 11 } } } }
                                        [ordered]@{ rank = 'deprecated'; mainsnak = [ordered]@{ snaktype = 'value'; datavalue = [ordered]@{ type = 'time'; value = [ordered]@{ time = '+1886-01-01T00:00:00Z'; precision = 9 } } } }
                                    )
                                }
                            }
                        }
                    })
                $found = Get-LambekWorldOnline -Id 'Q34836' -Property 'P570' -Language 'pt'
                $found.Values | Should -Be @('1885-07-23')
                $found.Label | Should -Be 'Ulysses S. Grant'
                $found.Day | Should -Be '2026-12-09'
                # (a question whose answer was never frozen gets none: nothing is asked)
                Get-LambekWorldOnline -Id 'Q90' -Property 'P1082' -Language 'pt' | Should -BeNullOrEmpty
            }
            finally {
                $script:WorldCache = $null
                Remove-Item -LiteralPath $folder -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }
}
