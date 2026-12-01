BeforeAll {
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force
    Import-LambekPack -Path "$PSScriptRoot/../../dsl/files" | Out-Null

    function Ask {
        param([string] $Text)
        return ((New-LambekPlan $Text | ConvertTo-LambekAnswer) -join "`n")
    }
}

AfterAll {
    InModuleScope Lambek { Clear-LambekTold; $script:Told = $null }
}

Describe 'How many there are of a thing, told and asked' {

    BeforeEach {
        InModuleScope Lambek { Clear-LambekTold; $script:Told = $null }
    }

    It 'keeps it as told and answers with it, in <Language>' -ForEach @(
        @{ Language = 'fr'; Told = 'Il y a 3 chats.'; Again = 'Il y a 5 chats.'; Asked = 'Combien y a-t-il de chats ?'; Forget = "Oublie qu'il y a 5 chats." }
        @{ Language = 'en'; Told = 'There are three cats.'; Again = 'There are 5 cats.'; Asked = 'How many cats are there?'; Forget = 'Forget that there are 5 cats.' }
        @{ Language = 'de'; Told = 'Es gibt 3 Katzen.'; Again = 'Es gibt 5 Katzen.'; Asked = 'Wie viele Katzen gibt es?'; Forget = 'Vergiss, dass es 5 Katzen gibt.' }
        @{ Language = 'es'; Told = 'Hay 3 gatos.'; Again = 'Hay 5 gatos.'; Asked = '¿Cuántos gatos hay?'; Forget = 'Olvida que hay 5 gatos.' }
        @{ Language = 'it'; Told = 'Ci sono 3 gatti.'; Again = 'Ci sono 5 gatti.'; Asked = 'Quanti gatti ci sono?'; Forget = 'Dimentica che ci sono 5 gatti.' }
        @{ Language = 'pt'; Told = 'Há 3 gatos.'; Again = 'Há 5 gatos.'; Asked = 'Quantos gatos há?'; Forget = 'Esquece que há 5 gatos.' }
        @{ Language = 'nl'; Told = 'Er zijn 3 katten.'; Again = 'Er zijn 5 katten.'; Asked = 'Hoeveel katten zijn er?'; Forget = 'Vergeet dat er 5 katten zijn.' }
    ) {
        Ask $Told | Should -BeLike "*$Told*"
        Ask $Asked | Should -BeLike '3 *'
        # (the last number told holds, and the one it replaces is said)
        Ask $Again | Should -BeLike "*$Told*"
        Ask $Asked | Should -BeLike '5 *'
        $null = Ask $Forget
        Ask $Asked | Should -Not -Match '\d'
    }

    It 'never reads "il y a" as someone who has' {
        $null = Ask 'Minou est un chat.'
        Ask 'Il y a 3 chats.' | Should -Not -BeLike '*Minou*'
    }

    It 'says it was not told how many there are' {
        $null = Ask 'Minou est un chat.'
        Ask 'Combien y a-t-il de chats ?' | Should -Be "Cela ne m'a pas été dit."
    }
}

Describe 'Who is of a kind, as told' {

    BeforeEach {
        InModuleScope Lambek { Clear-LambekTold; $script:Told = $null }
    }

    It 'names who was told to be of it, never takes the kind for a name, in <Language>' -ForEach @(
        @{ Language = 'fr'; Told = 'Rex est un chien.'; Asked = 'Qui est un chien ?' }
        @{ Language = 'en'; Told = 'Rex is a dog.'; Asked = 'Who is a dog?' }
        @{ Language = 'de'; Told = 'Rex ist ein Hund.'; Asked = 'Wer ist ein Hund?' }
        @{ Language = 'es'; Told = 'Rex es un perro.'; Asked = '¿Quién es un perro?' }
        @{ Language = 'it'; Told = 'Rex è un cane.'; Asked = 'Chi è un cane?' }
        @{ Language = 'pt'; Told = 'Rex é um cão.'; Asked = 'Quem é um cão?' }
        @{ Language = 'nl'; Told = 'Rex is een hond.'; Asked = 'Wie is een hond?' }
    ) {
        $null = Ask $Told
        Ask $Asked | Should -Match 'Rex'
    }

    It 'reads a sentence in its own language after rules told in another' {
        $null = Ask 'Rex is a dog.'
        $null = Ask 'All dogs are animals.'
        InModuleScope Lambek { $script:Told = [System.Collections.Generic.List[object]]::new() }
        $null = Ask 'Rex is een hond.'
        $null = Ask 'Alle honden zijn dieren.'
        Ask 'Wie is een dier?' | Should -Match 'Rex'
    }
}
