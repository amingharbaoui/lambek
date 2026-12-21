BeforeAll {
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force
    Import-LambekPack -Path "$PSScriptRoot/../../dsl/files" | Out-Null

    function Send-TestReaction {
        param([string] $Emoji, [string] $Language)
        $line = ConvertTo-Json -Compress -InputObject ([ordered]@{ id = 1; method = 'react'; params = [ordered]@{ emoji = $Emoji; language = $Language } })
        (& (Get-Module Lambek) { param($Line) Invoke-LambekHostRequest -Line $Line -AuditPath (Join-Path $TestDrive 'audit.jsonl') } $line | ConvertFrom-Json -AsHashtable).result
    }
}

Describe 'Reactions: an emoji read as the words Unicode gives it' {

    It 'reads <Emoji> in <Language> as <Act>' -ForEach @(
        # (thumb up: "d'accord", "super"; thumb down: "non"; folded hands: "merci")
        @{ Emoji = [char]::ConvertFromUtf32(0x1F44D); Language = 'fr'; Act = 'agree' }
        @{ Emoji = [char]::ConvertFromUtf32(0x1F44E); Language = 'fr'; Act = 'disagree' }
        @{ Emoji = [char]::ConvertFromUtf32(0x1F64F); Language = 'fr'; Act = 'thanks' }
        @{ Emoji = [char]::ConvertFromUtf32(0x1F44D); Language = 'en'; Act = 'agree' }
        @{ Emoji = [char]::ConvertFromUtf32(0x1F44E); Language = 'en'; Act = 'disagree' }
        @{ Emoji = [char]::ConvertFromUtf32(0x1F44D); Language = 'de'; Act = 'agree' }
        # ("schlecht": no word that denies, but the contrary of "gut", a word of agreement)
        @{ Emoji = [char]::ConvertFromUtf32(0x1F44E); Language = 'de'; Act = 'disagree' }
    ) {
        (Send-TestReaction -Emoji $Emoji -Language $Language).act | Should -Be $Act
    }

    It 'reads an emoji in any skin tone as the emoji itself' {
        (Send-TestReaction -Emoji ([char]::ConvertFromUtf32(0x1F44E) + [char]::ConvertFromUtf32(0x1F3FD)) -Language 'fr').act | Should -Be 'disagree'
    }

    It 'asks what is wrong after a thumb down, and says nothing after a thumb up' {
        (Send-TestReaction -Emoji ([char]::ConvertFromUtf32(0x1F44E)) -Language 'fr').answer | Should -BeLike "Qu'est-ce qui ne va pas*"
        (Send-TestReaction -Emoji ([char]::ConvertFromUtf32(0x1F44D)) -Language 'fr').answer | Should -Be ''
    }

    It 'says honestly when it does not know what a reaction means' {
        $laugh = [char]::ConvertFromUtf32(0x1F602)
        $read = Send-TestReaction -Emoji $laugh -Language 'en'
        $read.act | Should -Be 'unknown'
        $read.answer | Should -Be "I saw your reaction $laugh, but I do not know what it means here. Can you tell me in words?"
    }

    It 'never runs a plan: a thumb up is no yes to an order' {
        # (the reaction has no context, no plan, no chat: nothing it could run)
        $read = Send-TestReaction -Emoji ([char]::ConvertFromUtf32(0x1F44D)) -Language 'en'
        $read.Keys | Should -Not -Contain 'steps'
        $read.Keys | Should -Not -Contain 'kind'
    }

    It 'gives the emoji to react with, by group, with their names in the language' {
        $line = ConvertTo-Json -Compress -InputObject ([ordered]@{ id = 1; method = 'emojis'; params = [ordered]@{ language = 'fr' } })
        $list = (& (Get-Module Lambek) { param($Line) Invoke-LambekHostRequest -Line $Line -AuditPath (Join-Path $TestDrive 'audit.jsonl') } $line | ConvertFrom-Json -AsHashtable).result
        $list.groups.Count | Should -BeGreaterOrEqual 9
        $list.groups[0].name | Should -Be 'smileys et émotions'
        $thumb = @($list.groups.emojis | Where-Object { $_.emoji -eq [char]::ConvertFromUtf32(0x1F44D) })
        $thumb.Count | Should -Be 1
        $thumb[0].label | Should -Be 'pouce vers le haut'
        $thumb[0].tags | Should -Contain 'oui'
    }
}
