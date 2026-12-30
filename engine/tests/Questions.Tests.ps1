BeforeAll {
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force
    Import-LambekPack -Path "$PSScriptRoot/../../dsl/files" | Out-Null
    $env:LAMBEK_OFFLINE = '1'

    function Get-Reduced {
        param([string] $Text, [string] $Language)
        InModuleScope Lambek -Parameters @{ Text = $Text; Language = $Language } { Resolve-LambekReducedQuestion -Text $Text -Language $Language }
    }
    # A conversation: each message in turn, the answer to the last one
    function Get-LastAnswer {
        param([string[]] $Said)
        $answer = $null
        try { foreach ($message in $Said) { $answer = New-LambekPlan $message | ConvertTo-LambekAnswer } }
        finally { InModuleScope Lambek { (Get-LambekTold).Clear(); (Get-LambekToldJournal).Clear() } }
        return "$answer"
    }
}

Describe 'A question about the world reduced to s' {

    It 'answers "<Text>" (<Language>)' -ForEach @(
        @{ Language = 'en'; Text = 'When did the author who wrote Dune die?'; Answer = '^February 11, 1986\.' }
        @{ Language = 'fr'; Text = "Quand est décédé l'auteur de Dune ?"; Answer = '^11 février 1986\.' }
        @{ Language = 'es'; Text = '¿Quién escribió Guerra y paz?'; Answer = 'Tolst' }
        @{ Language = 'de'; Text = 'Wer schrieb Krieg und Frieden?'; Answer = 'Tolstoi' }
        @{ Language = 'it'; Text = 'Chi ha scritto Guerra e pace?'; Answer = 'Tolstoj' }
        @{ Language = 'pt'; Text = 'Quem escreveu Guerra e Paz?'; Answer = 'Tolst' }
    ) {
        (Get-Reduced -Text $Text -Language $Language).Reply | Should -Match $Answer
    }

    It 'joins two relations' {
        (Get-Reduced -Text 'Which movie was directed by Sam Mendes and starred Kevin Spacey?' -Language 'en').Reply | Should -Match '^American Beauty\.'
    }

    It 'gives the types it reduced, and they leave s alone' {
        $read = Get-Reduced -Text 'When did the author who wrote Dune die?' -Language 'en'
        $read.Types | Should -Be 's t^l n n^l n n^r t'
        InModuleScope Lambek -Parameters @{ Types = $read.Types } {
            @((Invoke-LambekReduction -SimpleTypes @(ConvertFrom-LambekType -Type $Types)).Leftover) | Should -Be @(0)
        }
    }

    It 'says each step and where it was read' {
        $lines = (Get-Reduced -Text 'When did the author who wrote Dune die?' -Language 'en').Reply -split "`n"
        $lines[1] | Should -Match '^- Dune -> author -> Frank Herbert \(Wikidata'
        $lines[2] | Should -Match '^- Frank Herbert -> date of death -> February 11, 1986 \(Wikidata'
    }

    It 'says nothing of "<Text>"' -ForEach @(
        # a word that showed no meaning, a place where a person is asked, a count, a denial, a slice that is not whole
        @{ Text = 'Who killed the author of Dune?' }
        @{ Text = "What is Rihanna's first name?" }
        @{ Text = 'When did Titanic sink?' }
        @{ Text = 'How many books did Tolkien write?' }
        @{ Text = 'Who did not write Dune?' }
        @{ Text = 'What is the first album of Rihanna?' }
        @{ Text = 'What was the first movie directed by M. Night Shyamalan?' }
        @{ Text = 'What is the fastest car of Dune?' }
        @{ Text = 'Who might have written Dune?' }
        # a few of many are no answer, and a daughter is no mother
        @{ Text = 'Who is the daughter of Robert Kennedy married to?' }
        @{ Text = 'Which movie was directed by Steven Spielberg?' }
    ) {
        Get-Reduced -Text $Text -Language 'en' | Should -BeNullOrEmpty
    }

    It 'is learned for no word by hand: the file says what it was learned from' -ForEach @('en', 'fr', 'de', 'es', 'it', 'pt') {
        Get-Content -LiteralPath "$PSScriptRoot/../Lambek/Data/Knowledge/$_.questions" -TotalCount 1 | Should -Match '^# lambek-questions 1\tMintaka train \(CC BY 4\.0'
    }
}

Describe 'A world that was told' {

    It 'answers "<Ask>" after "<Tell>"' -ForEach @(
        @{ Tell = @('Zorg wrote Blip.'); Ask = 'Who is the author of Blip?'; Answer = '^Zorg\.' }
        @{ Tell = @('Blip was directed by Zorg.'); Ask = 'Who directed Blip?'; Answer = '^Zorg\.' }
        @{ Tell = @('Zorg a réalisé le film Blip.'); Ask = 'Qui est le réalisateur de Blip ?'; Answer = '^Zorg\.' }
        @{ Tell = @('Blip a été réalisé par Zorg.'); Ask = 'Qui a réalisé Blip ?'; Answer = '^Zorg\.' }
        @{ Tell = @('Zorg escribió Blip.'); Ask = '¿Quién es el autor de Blip?'; Answer = 'Zorg' }
        @{ Tell = @('Zorg wrote Blip.', 'Zorg died in 1990.'); Ask = 'When did the author who wrote Blip die?'; Answer = '^1990\.' }
        @{ Tell = @('Zorg a écrit Blip.', 'Zorg est mort en 1990.'); Ask = "Quand est mort l'auteur de Blip ?"; Answer = '^1990\.' }
    ) {
        Get-LastAnswer -Said (@($Tell) + $Ask) | Should -Match $Answer
    }

    It 'shows the sentence it was told in' {
        Get-LastAnswer -Said 'Zorg wrote Blip.', 'Who is the author of Blip?' | Should -Match 'Blip -> author -> Zorg \("Zorg wrote Blip"\)'
    }

    It 'reads what was told in one language and asked in another' {
        Get-LastAnswer -Said 'Zorg wrote Blip.', "Qui est l'auteur de Blip ?" | Should -Match '^Zorg\.'
    }

    It 'learns nothing from "<Tell>"' -ForEach @(
        @{ Tell = 'Zorg did not write Blip.' }
        @{ Tell = 'Zorg might have written Blip.' }
        @{ Tell = "Zorg n'a pas écrit Blip." }
        @{ Tell = 'Did Zorg write Blip?' }
    ) {
        Get-LastAnswer -Said $Tell, 'Who is the author of Blip?' | Should -Not -Match 'Zorg\.\s*(\n|$)'
    }

    It 'never gives a brother for a sister, nor a husband for a wife: "<Ask>" after "<Tell>"' -ForEach @(
        @{ Tell = 'Paul is the brother of Julie.'; Ask = 'Who is the sister of Julie?'; Not = 'Paul\.\s*(\n|$)' }
        @{ Tell = 'Paul est le frère de Julie.'; Ask = 'Qui est la sœur de Julie ?'; Not = '^Paul\.' }
        @{ Tell = 'Paul est le mari de Julie.'; Ask = 'Qui est la femme de Julie ?'; Not = '^Paul\.' }
    ) {
        Get-LastAnswer -Said $Tell, $Ask | Should -Not -Match $Not
    }

    It 'keeps the answer of what was told in its own words' {
        Get-LastAnswer -Said 'Paul est le frère de Julie.', 'Qui est le frère de Julie ?' | Should -Match 'Paul est le frère de Julie'
    }

    It 'takes the name after "by" for who did it' {
        InModuleScope Lambek {
            $fact = Read-LambekWorldTold -Text 'Blip was directed by Zorg.' -Language 'en' -World ([LambekWorld]::new($null, [string[]] @()))
            $fact -join ' ' | Should -Be 'Blip P57 Zorg'
            $fact = Read-LambekWorldTold -Text 'Zorg directed Blip.' -Language 'en' -World ([LambekWorld]::new($null, [string[]] @()))
            $fact -join ' ' | Should -Be 'Blip P57 Zorg'
        }
    }
}

Describe 'Old days' {

    It 'says a day before the Gregorian calendar as it was lived: <Read> is <Lived>' -ForEach @(
        @{ Read = '1321-09-22'; Lived = '1321-09-14' }
        @{ Read = '-43-03-13'; Lived = '-43-03-15' }
        @{ Read = '-62-09-21'; Lived = '-62-09-23' }
        @{ Read = '1582-10-14'; Lived = '1582-10-04' }
        @{ Read = '1582-10-15'; Lived = '1582-10-15' }
        @{ Read = '1986-02-11'; Lived = '1986-02-11' }
    ) {
        [LambekFacts]::AsLived($Read) | Should -Be $Lived
    }

    It 'counts the years before our era as people do, and says which calendar when a day has two dates' {
        New-LambekPlan 'Quand est mort Jules César ?' | ConvertTo-LambekAnswer | Should -Match '15 mars 44 av\. J\.-C\.'
        New-LambekPlan 'When did Shakespeare die?' | ConvertTo-LambekAnswer | Should -Match 'May 3, 1616 \(Gregorian calendar\)'
    }

    It 'writes a day as the language does' {
        InModuleScope Lambek {
            Format-LambekWorldDay -Value '1986-02-11' -Language 'de' | Should -Be '11. Februar 1986'
            Format-LambekWorldDay -Value '1986-02-01' -Language 'fr' | Should -Be '1er février 1986'
            Format-LambekWorldDay -Value '1616-05-03' -Language 'es' | Should -Be '1616'
            Format-LambekWorldDay -Value '-43-03-15' -Language 'pt' | Should -BeNullOrEmpty
        }
    }
}
