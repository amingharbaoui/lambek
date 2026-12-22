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

Describe 'How many one has, told and asked' {

    BeforeEach {
        InModuleScope Lambek { Clear-LambekTold; $script:Told = $null }
    }

    It 'answers with the number told and the sentence it was told in, in <Language>' -ForEach @(
        @{ Language = 'fr'; Told = "J'ai 3 chats."; Asked = 'Combien de chats ai-je ?'; Other = 'Ma sœur a 2 chiens.'; OtherAsked = 'Combien de chiens a ma sœur ?' }
        @{ Language = 'en'; Told = 'I have 3 cats.'; Asked = 'How many cats do I have?'; Other = 'My sister has 2 dogs.'; OtherAsked = 'How many dogs does my sister have?' }
        @{ Language = 'de'; Told = 'Ich habe 3 Katzen.'; Asked = 'Wie viele Katzen habe ich?'; Other = 'Meine Schwester hat 2 Hunde.'; OtherAsked = 'Wie viele Hunde hat meine Schwester?' }
        @{ Language = 'es'; Told = 'Tengo 3 gatos.'; Asked = '¿Cuántos gatos tengo?'; Other = 'Mi hermana tiene 2 perros.'; OtherAsked = '¿Cuántos perros tiene mi hermana?' }
        @{ Language = 'it'; Told = 'Ho 3 gatti.'; Asked = 'Quanti gatti ho?'; Other = 'Mia sorella ha 2 cani.'; OtherAsked = 'Quanti cani ha mia sorella?' }
        @{ Language = 'pt'; Told = 'Tenho 3 gatos.'; Asked = 'Quantos gatos tenho?'; Other = 'A minha irmã tem 2 cães.'; OtherAsked = 'Quantos cães tem a minha irmã?' }
        @{ Language = 'nl'; Told = 'Ik heb 3 katten.'; Asked = 'Hoeveel katten heb ik?'; Other = 'Mijn zus heeft 2 honden.'; OtherAsked = 'Hoeveel honden heeft mijn zus?' }
    ) {
        $null = Ask $Told
        $null = Ask $Other
        $mine = Ask $Asked
        $mine | Should -BeLike '3 *'
        @($mine -split "`n").Count | Should -Be 2
        Ask $OtherAsked | Should -BeLike '2 *'
    }

    It 'reads the French verb said before its subject: <Asked>' -ForEach @(
        @{ Asked = 'Combien de chats ai-je ?'; Number = '3' }
        @{ Asked = 'Combien ai-je de chats ?'; Number = '3' }
        @{ Asked = 'Combien de chiens ma sœur a-t-elle ?'; Number = '2' }
        @{ Asked = 'Combien de chiens a-t-elle ?'; Number = '2' }
    ) {
        $null = Ask "J'ai 3 chats."
        $null = Ask 'Ma sœur a 2 chiens.'
        Ask $Asked | Should -BeLike "$Number *"
    }

    It 'says back what is told of the one who speaks as said to him, where the language leaves the subject out' {
        Ask 'Tengo 3 gatos.' | Should -BeLike '*Tienes 3 gatos*'
        Ask 'Ho 3 gatti.' | Should -BeLike '*Hai 3 gatti*'
        Ask 'Mi hermana tiene 2 perros.' | Should -BeLike '*Tu hermana tiene 2 perros*'
    }

    It 'learns the word that says the speaker as a subject, only where it is one: <Language> <Person>' -ForEach @(
        @{ Language = 'es'; Person = '1'; Word = 'yo' }
        @{ Language = 'es'; Person = '2'; Word = "t$([char] 0xFA)" }
        @{ Language = 'it'; Person = '1'; Word = 'io' }
        @{ Language = 'it'; Person = '2'; Word = 'tu' }
        @{ Language = 'pt'; Person = '1'; Word = 'eu' }
    ) {
        InModuleScope Lambek -Parameters @{ Language = $Language; Person = $Person } { Get-LambekDroppedSpeaker -Language $Language -Person $Person } | Should -BeExactly $Word
    }

    It 'never reads a verb said for others as said by the speaker' {
        # ("sono" is "I am" and "they are")
        InModuleScope Lambek {
            $request = ConvertTo-LambekRequest -Text 'Sono 3 gatti.' -Language 'it'
            $reading = Get-LambekGeneralReading -Request $request
            if ($reading -and $reading.PSObject.Properties['Agent']) { $reading.Agent | Should -Not -Be 'speaker' }
        }
    }

    It 'reads the word that opens a question in Spanish' {
        InModuleScope Lambek { (Get-LambekToken -Text "$([char] 0xBF)cuantos gatos tengo?").Tokens } | Should -Be @('cuantos', 'gatos', 'tengo')
    }

    It 'keeps aside the words joined by hyphens, without reading them' {
        $tokens = InModuleScope Lambek { Get-LambekToken -Text 'delete read-only files' }
        $tokens.Tokens | Should -Be @('delete', 'files')
        $tokens.Joined | Should -Be @('read-only')
    }
}

Describe 'None of a thing' {

    BeforeEach {
        InModuleScope Lambek { Clear-LambekTold; $script:Told = $null }
    }

    It 'keeps it as none, after a number told or alone, in <Language>' -ForEach @(
        @{ Language = 'fr'; Before = 'Il y a 3 chats.'; None = "Il n'y a pas de chat."; Asked = 'Combien y a-t-il de chats ?' }
        @{ Language = 'en'; Before = 'There are 3 cats.'; None = 'There are no cats.'; Asked = 'How many cats are there?' }
        @{ Language = 'de'; Before = 'Es gibt 3 Katzen.'; None = 'Es gibt keine Katzen.'; Asked = 'Wie viele Katzen gibt es?' }
        @{ Language = 'es'; Before = 'Hay 3 gatos.'; None = 'No hay gatos.'; Asked = '¿Cuántos gatos hay?' }
        @{ Language = 'it'; Before = 'Ci sono 3 gatti.'; None = 'Non ci sono gatti.'; Asked = 'Quanti gatti ci sono?' }
        @{ Language = 'pt'; Before = 'Há 3 gatos.'; None = 'Não há gatos.'; Asked = 'Quantos gatos há?' }
        @{ Language = 'nl'; Before = 'Er zijn 3 katten.'; None = 'Er zijn geen katten.'; Asked = 'Hoeveel katten zijn er?' }
    ) {
        $null = Ask $Before
        # (what it replaces is said)
        Ask $None | Should -BeLike "*$($Before.TrimEnd('.'))*"
        Ask $Asked | Should -BeLike '0 *'
    }

    It 'never reads "de" alone as saying none' {
        Ask 'Il y a de chats.' | Should -Not -BeLike '*0*'
    }
}

Describe 'More named as his than he said he has' {

    BeforeEach {
        InModuleScope Lambek { Clear-LambekTold; $script:Told = $null }
    }

    It 'says they cannot all be true, in <Language>' -ForEach @(
        @{ Language = 'fr'; Have = "J'ai 1 chat."; One = 'Minou est mon chat.'; Two = 'Tom est mon chat.' }
        @{ Language = 'en'; Have = 'I have 1 cat.'; One = 'Minou is my cat.'; Two = 'Tom is my cat.' }
        @{ Language = 'de'; Have = 'Ich habe 1 Katze.'; One = 'Minou ist meine Katze.'; Two = 'Tom ist meine Katze.' }
        @{ Language = 'es'; Have = 'Tengo 1 gato.'; One = 'Minou es mi gato.'; Two = 'Tom es mi gato.' }
        @{ Language = 'it'; Have = 'Ho 1 gatto.'; One = 'Minou è il mio gatto.'; Two = 'Tom è il mio gatto.' }
        @{ Language = 'pt'; Have = 'Tenho 1 gato.'; One = 'Minou é o meu gato.'; Two = 'Tom é o meu gato.' }
        @{ Language = 'nl'; Have = 'Ik heb 1 kat.'; One = 'Minou is mijn kat.'; Two = 'Tom is mijn kat.' }
    ) {
        $clash = InModuleScope Lambek -Parameters @{ Language = $Language } { (Get-LambekCategoryVocabulary -Language $Language).Data['Clash'] }
        Ask $Have | Should -Not -BeLike "*$clash*"
        Ask $One | Should -Not -BeLike "*$clash*"
        $said = Ask $Two
        $said | Should -BeLike "*$clash*"
        @($said -split "`n" | Where-Object { $_ -like '- *' }).Count | Should -Be 3
    }

    It 'says nothing when as many are named as he has, or when the thing is another' {
        $null = Ask "J'ai 2 chats."
        Ask 'Minou est mon chat.' | Should -Not -BeLike '*vraies ensemble*'
        Ask 'Tom est mon chat.' | Should -Not -BeLike '*vraies ensemble*'
        Ask 'Rex est mon chien.' | Should -Not -BeLike '*vraies ensemble*'
    }

    It 'says nothing for a thing he sees, not has' {
        $null = Ask 'Je vois 1 chat.'
        $null = Ask 'Minou est mon chat.'
        Ask 'Tom est mon chat.' | Should -Not -BeLike '*vraies ensemble*'
    }

    It 'says it when several are named at once, the sentence said once' {
        $null = Ask "J'ai 2 chats."
        $said = Ask 'Minou, Tom et Felix sont mes chats.'
        $said | Should -BeLike '*vraies ensemble*'
        @($said -split "`n" | Where-Object { $_ -eq '- Minou, Tom et Felix sont vos chats.' }).Count | Should -Be 1
    }
}

Describe 'Who is one''s own, told several at once' {

    BeforeEach {
        InModuleScope Lambek { Clear-LambekTold; $script:Told = $null }
    }

    It 'names each, with everything told of anyone, the sentence said once' {
        $null = Ask 'Minou, Tom and Felix are my cats.'
        $null = Ask 'Rex is my cat.'
        $said = Ask 'Who are my cats?'
        $said | Should -BeLike 'Minou, Tom, Felix and Rex.*'
        @($said -split "`n" | Where-Object { $_ -eq '- Minou, Tom and Felix are your cats.' }).Count | Should -Be 1
    }

    It 'joins the names with the word learned for "and", in a language whose dialogue was learned' {
        $null = Ask 'Minou ist meine Katze.'
        $null = Ask 'Tom ist meine Katze.'
        Ask 'Wer ist meine Katze?' | Should -BeLike 'Minou und Tom.*'
    }

    It 'turns a word that says whose to the one spoken to, in Dutch' {
        Ask 'Minou is mijn kat.' | Should -BeLike '*Minou is jouw kat*'
        Ask 'Wie is mijn kat?' | Should -BeLike '*Minou*'
    }
}

Describe 'Who, asked of several and of who is not' {

    BeforeEach {
        InModuleScope Lambek { Clear-LambekTold; $script:Told = $null }
    }

    It 'names everyone it follows of, and who it follows is not, in <Language>' -ForEach @(
        @{ Language = 'fr'; Told = @('Tous les chiens sont des animaux.', 'Tous les chats sont des animaux.', "Aucun chat n'est un chien.", 'Rex est un chien.', 'Minou est un chat.'); Which = 'Quels sont les animaux ?'; Both = 'Rex et Minou.'; WhoNot = "Qui n'est pas un chien ?" }
        @{ Language = 'en'; Told = @('All dogs are animals.', 'All cats are animals.', 'No cat is a dog.', 'Rex is a dog.', 'Minou is a cat.'); Which = 'Which ones are animals?'; Both = 'Rex and Minou.'; WhoNot = 'Who is not a dog?' }
        @{ Language = 'de'; Told = @('Alle Hunde sind Tiere.', 'Alle Katzen sind Tiere.', 'Keine Katze ist ein Hund.', 'Rex ist ein Hund.', 'Minou ist eine Katze.'); Which = 'Welche sind Tiere?'; Both = 'Rex und Minou.'; WhoNot = 'Wer ist kein Hund?' }
        @{ Language = 'nl'; Told = @('Alle honden zijn dieren.', 'Alle katten zijn dieren.', 'Geen kat is een hond.', 'Rex is een hond.', 'Minou is een kat.'); Which = 'Welke zijn dieren?'; Both = 'Rex en Minou.'; WhoNot = 'Wie is geen hond?' }
    ) {
        foreach ($line in $Told) { $null = Ask $line }
        ((Ask $Which) -split "`n")[0] | Should -BeExactly $Both
        $not = Ask $WhoNot
        ($not -split "`n")[0] | Should -BeLike 'Minou*'
        ($not -split "`n")[0] | Should -Not -BeLike '*Rex*'
    }
}
