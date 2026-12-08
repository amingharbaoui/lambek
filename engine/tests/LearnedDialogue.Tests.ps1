BeforeAll {
    $env:LAMBEK_DATA = Join-Path $TestDrive 'data'
    Import-Module (Join-Path $PSScriptRoot '../Lambek/Lambek.psd1') -Force
    function Tell {
        param([string[]] $Sentences)
        foreach ($sentence in $Sentences) { $null = New-LambekPlan -Text $sentence }
    }
    function Ask {
        param([string] $Question)
        (New-LambekPlan -Text $Question | ConvertTo-LambekAnswer) -join "`n"
    }
}

Describe 'A dialogue learned, not written' {

    BeforeEach {
        InModuleScope Lambek { Clear-LambekTold; $script:Told = $null }
    }

    # The languages with no dialogue written for them talk with the one learned from their treebanks and from sentences
    # translated from English (tools/Learn-LambekDialogue.ps1): told rules and facts, then asked
    It 'reasons in <Language>: <Question>' -ForEach @(
        @{ Language = 'de'; Told = 'jeder Hund ist ein Tier', 'Rex ist ein Hund'; Question = 'ist Rex ein Tier?'; Said = "Ja. Rex ist ein Tier.*- jeder Hund ist ein Tier*- Rex ist ein Hund*" }
        @{ Language = 'de'; Told = 'kein Fisch ist ein Säugetier', 'Nemo ist ein Fisch'; Question = 'ist Nemo ein Säugetier?'; Said = 'Nein.*- kein Fisch ist ein Säugetier*' }
        @{ Language = 'de'; Told = 'alle Hunde bellen', 'Rex ist ein Hund'; Question = 'bellt Rex?'; Said = 'Ja. Rex bellt.*' }
        @{ Language = 'de'; Told = 'Rex ist ein Hund', 'jeder Hund ist ein Tier'; Question = 'ist Rex ein Tier?'; Said = 'Ja. Rex ist ein Tier.*' }
        @{ Language = 'es'; Told = 'todos los perros son animales', 'Rex es un perro'; Question = '¿es Rex un animal?'; Said = 'Sí. Rex es un animal.*' }
        @{ Language = 'es'; Told = 'ningún pez es un mamífero', 'Nemo es un pez'; Question = '¿es Nemo un mamífero?'; Said = 'No.*' }
        @{ Language = 'nl'; Told = 'elke hond is een dier', 'Rex is een hond'; Question = 'is Rex een dier?'; Said = 'Ja. Rex is een dier.*' }
        @{ Language = 'nl'; Told = 'geen vis is een zoogdier', 'Nemo is een vis'; Question = 'is Nemo een zoogdier?'; Said = 'Nee.*' }
        @{ Language = 'pt'; Told = 'todos os cães são animais', 'Rex é um cão'; Question = 'Rex é um animal?'; Said = 'Sim. Rex é um animal.*' }
        @{ Language = 'pt'; Told = 'nenhum peixe é um mamífero', 'Nemo é um peixe'; Question = 'Nemo é um mamífero?'; Said = 'Não.*' }
        @{ Language = 'it'; Told = 'ogni cane è un animale', 'Rex è un cane'; Question = 'Rex è un animale?'; Said = 'Sì. Rex è un animale.*' }
        @{ Language = 'it'; Told = 'tutti i cani mangiano carne', 'Rex è un cane'; Question = 'Rex mangia carne?'; Said = 'Sì. Rex mangia carne.*' }
        # (two names told together, each told on its own: "zijn" after the second is the verb, not "his")
        @{ Language = 'nl'; Told = 'Bello en Kiki zijn katten', 'alle katten slapen'; Question = 'slaapt Kiki?'; Said = 'Ja. Kiki slaapt.*' }
        @{ Language = 'es'; Told = 'Bello y Kiki son gatos', 'todos los gatos comen pescado'; Question = '¿come Kiki pescado?'; Said = 'Sí. Kiki come pescado.*' }
        # (who: the word that asks it learned from sentences translated from English)
        @{ Language = 'de'; Told = 'alle Katzen sind Tiere', 'Kiki ist eine Katze'; Question = 'wer ist ein Tier?'; Said = 'Kiki ist ein Tier.*- Kiki ist eine Katze*' }
        @{ Language = 'pt'; Told = 'todos os gatos são animais', 'Kiki é um gato'; Question = 'quem é um animal?'; Said = 'Kiki é um animal.*' }
        @{ Language = 'it'; Told = 'tutti i gatti sono animali', 'Kiki è un gatto'; Question = 'chi è un animale?'; Said = 'Kiki è un animale.*' }
        # (who does, said back with the sentence the language says a doing with)
        @{ Language = 'nl'; Told = 'alle katten slapen', 'Kiki is een kat'; Question = 'wie slaapt?'; Said = 'Kiki slaapt.*- alle katten slapen*' }
        @{ Language = 'de'; Told = 'alle Katzen schlafen', 'Kiki ist eine Katze'; Question = 'wer schläft?'; Said = 'Kiki schläft.*' }
        @{ Language = 'es'; Told = 'todos los perros ladran', 'Bello es un perro'; Question = '¿quién ladra?'; Said = 'Bello ladra.*' }
        @{ Language = 'pt'; Told = 'todos os cães ladram', 'Bello é um cão'; Question = 'quem ladra?'; Said = 'Bello ladra.*' }
        @{ Language = 'it'; Told = 'tutti i gatti dormono', 'Kiki è un gatto'; Question = 'chi dorme?'; Said = 'Kiki dorme.*' }
    ) {
        Tell $Told
        Ask $Question | Should -BeLike $Said
    }

    # (a "why?" alone, learned from the sentences translated from English, lists again what the answer rested on)
    It 'says again what an answer rested on, asked <Why> in <Language>' -ForEach @(
        @{ Language = 'de'; Told = 'jeder Hund ist ein Tier', 'Rex ist ein Hund'; Question = 'ist Rex ein Tier?'; Why = 'warum?' }
        @{ Language = 'es'; Told = 'todo perro es un animal', 'Rex es un perro'; Question = '¿es Rex un animal?'; Why = '¿por qué?' }
        @{ Language = 'nl'; Told = 'elke hond is een dier', 'Rex is een hond'; Question = 'is Rex een dier?'; Why = 'waarom?' }
        @{ Language = 'pt'; Told = 'todos os cães são animais', 'Rex é um cão'; Question = 'Rex é um animal?'; Why = 'por quê?' }
        @{ Language = 'it'; Told = 'ogni cane è un animale', 'Rex è un cane'; Question = 'Rex è un animale?'; Why = 'perché?' }
    ) {
        Tell $Told
        $null = Ask $Question
        $lines = @((Ask $Why) -split "`n")
        # (each said back as Lambek says it, a sentence of its own)
        $lines | Should -Contain "- $($Told[0])."
        $lines | Should -Contain "- $($Told[1])."
    }

    # (the words that take back what was told, learned from the sentences translated from English)
    It 'lets go of what is taken back in <Language>: <Taken>' -ForEach @(
        @{ Language = 'es'; Told = 'Rex es un perro', 'todos los perros ladran'; Taken = 'en realidad, Rex es un gato'; Question = '¿ladra Rex?'; Said = 'No sé.' }
        @{ Language = 'it'; Told = 'Rex è un cane', 'tutti i cani abbaiano'; Taken = 'mi sono sbagliato, Rex non è un cane'; Question = 'Rex abbaia?'; Said = 'Non lo so.' }
        @{ Language = 'nl'; Told = 'Rex is een hond', 'alle honden blaffen'; Taken = 'nee, Rex is een kat'; Question = 'blaft Rex?'; Said = 'Ik weet het niet.' }
    ) {
        Tell $Told
        Ask $Taken | Should -BeLike "*- $($Told[0])."
        Ask $Question | Should -Be $Said
    }

    # (what the dictionary says, "a dog is an animal", it knows and says so with its source, above; never what neither
    # was told nor is in the dictionary)
    It 'does not know what it was not told: <Question>' -ForEach @(
        @{ Told = 'Rex ist ein Hund'; Question = 'ist Rex eine Katze?'; Said = 'Ich weiß nicht.' }
        @{ Told = 'Rex es un perro'; Question = '¿es Rex un gato?'; Said = 'No sé.' }
    ) {
        Tell $Told
        Ask $Question | Should -Be $Said
    }

    It 'has its small words learned in <Language>' -ForEach @(
        @{ Language = 'de'; Article = 'ein'; Of = 'von'; Speaker = 'ich'; Yes = 'Ja.' }
        @{ Language = 'es'; Article = 'un'; Of = 'de'; Speaker = 'yo'; Yes = 'Sí.' }
        @{ Language = 'nl'; Article = 'een'; Of = 'van'; Speaker = 'ik'; Yes = 'Ja.' }
        @{ Language = 'pt'; Article = 'um'; Of = 'de'; Speaker = 'eu'; Yes = 'Sim.' }
        @{ Language = 'it'; Article = 'un'; Of = 'di'; Speaker = 'io'; Yes = 'Sì.' }
    ) {
        $dialogue = InModuleScope Lambek -Parameters $_ { param($Language) (Get-LambekLexicon -Language $Language).Dialogue }
        $dialogue['Learned'] | Should -BeTrue
        $dialogue['Categories']['Articles'] | Should -Contain $Article
        $dialogue['Categories']['Of'] | Should -Contain $Of
        $dialogue['Categories']['Speaker'] | Should -Contain $Speaker
        $dialogue['Categories']['YesShort'] | Should -Be $Yes
    }

    It 'tells a language by the words its forms hold when the small words tie' {
        InModuleScope Lambek {
            $tokens = Get-LambekLanguageToken -Text 'Rex es un perro'
            Get-LambekLanguage -Tokens $tokens -Forms | Should -Be 'es'
        }
    }

    It 'tells a language by how often its treebanks write the words, whatever one small word says: <Text>' -ForEach @(
        # ("come" is a small word of Italian; "ningun", "perro", "hierba" are written in Spanish)
        @{ Text = 'ningún perro come hierba'; Language = 'es'; Chat = $null }
        # (a close call is the chat's: "bellen" is also Dutch)
        @{ Text = 'alle Hunde bellen'; Language = 'de'; Chat = 'de' }
        @{ Text = 'nenhum cão come erva'; Language = 'pt'; Chat = 'pt' }
    ) {
        InModuleScope Lambek -Parameters @{ Text = $Text; Chat = $Chat } {
            param($Text, $Chat)
            $script:LanguageHint = $Chat
            try { Get-LambekLanguage -Tokens (Get-LambekLanguageToken -Text $Text) -Text $Text -Forms }
            finally { $script:LanguageHint = $null }
        } | Should -Be $Language
    }

    It 'reads a thing told with its own words and says it back in <Language>' -ForEach @(
        # ("no" of Portuguese is "em o", "in the", not the "no" of English: it says nothing against acting)
        # (said back from the other side: "minha" is "tua", the word learned where English says "your")
        @{ Language = 'pt'; Told = 'a minha mãe mora no Porto'; Said = '*tua mãe mora no Porto.*' }
        @{ Language = 'it'; Told = 'mia madre vive a Porto'; Said = '*madre vive a Porto.*' }
        @{ Language = 'es'; Told = 'mi madre vive en Oporto'; Said = '*madre vive en Oporto.*' }
        # (a verb its treebanks never tag for the person, or never saw for him: said as the language says it after the
        # word for the one spoken to, learned from its own sentences, General.Addressed)
        @{ Language = 'nl'; Told = 'Ik heb 3 katten.'; Said = '*Je hebt 3 katten.*' }
        @{ Language = 'nl'; Told = 'Ik ben een student.'; Said = '*Je bent een student.*' }
        @{ Language = 'pt'; Told = 'Tenho 3 gatos.'; Said = '*Você tem 3 gatos.*' }
        @{ Language = 'pt'; Told = 'Eu sou um estudante.'; Said = '*Você é um estudante.*' }
    ) {
        InModuleScope Lambek -Parameters @{ Told = $Told; Language = $Language } {
            param($Told, $Language)
            $script:LanguageHint = $Language
            try { (New-LambekPlan -Text $Told | ConvertTo-LambekAnswer) -join ' ' }
            finally { $script:LanguageHint = $null }
        } | Should -BeLike $Said
    }

    It 'learns which translation to say, and a word met where English says it' {
        $english = [string[]] @('No.', 'No.', 'a friend of mine', 'the end of it', 'a box full of toys', 'Hello.')
        $other = [string[]] @('Noe.', 'Nein.', 'ein Freund von mir', 'das Ende von ihm', 'eine Kiste voller Spielzeug', 'Nein, hallo.')
        [LambekDialogueWords]::Phrase($english, $other, 'No.') | Should -Be 'Nein.'
        [LambekDialogueWords]::Aligned($english, $other, 'of', [string[]] @('von', 'voller', 'mir'), 1, 12) | Should -Be 'von'
    }

    It 'learns the words a sentence opens with where English opens it with actually' {
        $english = [string[]] @('Actually, I am here.', 'Actually it works.', 'Actually, no.', 'Actually I know.', 'I am here.', 'It works.', 'In reality it is late.')
        $other = [string[]] @('Eigentlich bin ich hier.', 'Eigentlich geht es.', 'Eigentlich nicht.', 'Ich weiss es eigentlich.', 'Ich bin hier.', 'Es geht.', 'Eigentlich ist es spat.')
        # (met three times where English opens with it, and in four sentences it opens in all: kept; "ich", "es": not)
        [LambekDialogueWords]::Openings($english, $other, 'actually', 3, 3, 2) | Should -Be @('eigentlich')
        [LambekDialogueWords]::Openings($english, $other, 'actually', 3, 4, 2) | Should -BeNullOrEmpty
    }

    It 'knows the words learned that open a sentence taking back what was told: <Language>' -ForEach @(
        @{ Language = 'de'; Word = 'eigentlich' }
        @{ Language = 'nl'; Word = 'eigenlijk' }
        @{ Language = 'it'; Word = 'in realtà' }
        @{ Language = 'es'; Word = 'en realidad' }
        @{ Language = 'pt'; Word = 'na verdade' }
    ) {
        $data = InModuleScope Lambek -Parameters @{ Language = $Language } { param($Language) (Get-LambekCategoryVocabulary -Language $Language).Data }
        @($data['Actually']) | Should -Contain $Word
        @($data['Corrections']) | Should -Contain $Word
    }

    It 'counts in <Language> what was told with one thing, with a quantity, and not as thanks: <Question>' -ForEach @(
        # (one of a thing and several of it are one thing counted: "1 konijn" and "4 konijnen")
        @{ Language = 'nl'; Told = 'Ik heb 4 konijnen.', 'Mijn broer heeft 1 konijn.'; Question = 'Hoeveel konijnen hebben we?'; Said = '5 konijnen*' }
        @{ Language = 'it'; Told = 'Ho 2 gatti.', 'Mio fratello ha 1 gatto.'; Question = 'Quanti gatti abbiamo?'; Said = '3 gatti*' }
        # (a quantity read as a duration is told like any number of things)
        @{ Language = 'fr'; Told = "J'ai 2 jours et mon frère a 3 jours."; Question = 'Combien de jours avons-nous ?'; Said = '5 jours*' }
        @{ Language = 'en'; Told = 'I have 3 days.'; Question = 'How many days do I have?'; Said = '3 days*' }
        # (a number or a question with the word of a thanks is no thanks)
        @{ Language = 'es'; Told = 'Tengo 3 gracias.'; Question = '¿Cuántas gracias tengo?'; Said = '3 gracias*' }
        @{ Language = 'it'; Told = 'Ho 3 grazie.'; Question = 'Quante grazie ho?'; Said = '3 grazie*' }
        # (the noun said as it was written, not as a dictionary lists it first: "problèmes", not "pbs")
        @{ Language = 'fr'; Told = "J'ai 6 problèmes."; Question = 'Combien de problèmes ai-je ?'; Said = '6 problèmes*' }
    ) {
        InModuleScope Lambek -Parameters @{ Told = $Told; Question = $Question; Language = $Language } {
            param($Told, $Question, $Language)
            $script:LanguageHint = $Language
            try {
                foreach ($sentence in $Told) { $null = New-LambekPlan -Text $sentence | ConvertTo-LambekAnswer }
                (New-LambekPlan -Text $Question | ConvertTo-LambekAnswer) -join ' '
            }
            finally { $script:LanguageHint = $null }
        } | Should -BeLike $Said
    }

    It 'reasons the same whatever names and nouns it is told, in <Language>: <Question>' -ForEach @(
        # (a word with a capital that nothing of the language knows otherwise is a name: "Omar", not the verb "amar")
        @{ Language = 'pt'; Told = 'Omar é baixo'; Question = 'Omar é alto?'; Said = 'Não.*' }
        # (a side with no verb is no sentence: "Rex, Rudi" is two names)
        @{ Language = 'pt'; Told = 'Rex, Rudi e Bello são cães', 'todos os cães latem'; Question = 'Latem?'; Said = 'Sim.*' }
        # ("zijn" after a name the tagger never met is the verb)
        @{ Language = 'nl'; Told = 'Rex, Max en Omar zijn honden', 'alle honden blaffen'; Question = 'blaft Omar?'; Said = 'Ja.*' }
        # ("peuples" is "peuple", not "peupler")
        @{ Language = 'fr'; Told = 'Rudi est un peuple. Tous les peuples aboient.'; Question = 'Rudi aboie-t-il ?'; Said = 'Oui*' }
        # (the gender of a noun as its dictionary gives it: "er" is Kurt)
        @{ Language = 'de'; Told = 'Kurt ist ein Passagier. Er ist groß.'; Question = 'ist Kurt groß?'; Said = 'Ja.*' }
        # (an adjective before "als" is a comparative, however the tagger read it)
        @{ Language = 'de'; Told = 'Rex ist dünner als Nils.'; Question = 'Ist Nils dicker als Rex?'; Said = 'Ja.*' }
        # ("Mein Baum" said back as "Dein Baum", in the proof too)
        @{ Language = 'de'; Told = 'Mein Baum ist schwarz.'; Question = 'Ist mein Baum schwarz?'; Said = 'Ja. Dein Baum ist schwarz.*- Dein Baum ist schwarz*' }
        # (an article and the word after it are never one word typed apart: "a way" is not "away")
        @{ Language = 'en'; Told = 'Felix is a way.'; Question = 'Is Felix a way?'; Said = 'Yes*Felix is a way*' }
        # (one of a thing said as the lemma, not another word the dictionary lists: "un travail", not "un taf")
        @{ Language = 'fr'; Told = 'Bunny et Nils sont des travaux.'; Question = 'Bunny est-il des travaux ?'; Said = '*un travail*' }
        # (a correction takes back the kind told before, unless the two are near kinds in the dictionary)
        @{ Language = 'fr'; Told = 'Tweety est un avion.', 'En fait Tweety est un groupe.'; Question = 'Tweety est-il un avion ?'; Said = 'Je ne peux pas le conclure*' }
        # ("Deine" read as someone else's is still said back "Meine")
        @{ Language = 'de'; Told = 'Meine Krankheit ist klein.'; Question = 'Ist meine Krankheit klein?'; Said = 'Ja. Deine Krankheit ist klein.*- Deine Krankheit ist klein*' }
        # (a name says nothing of the language)
        @{ Language = 'nl'; Told = 'Ivan is relevant'; Question = 'is Ivan irrelevant?'; Said = 'Nee.*' }
        # ("yeux" and "oeil" are one kind)
        @{ Language = 'fr'; Told = 'tous les yeux qui miaulent sont contents', 'Nils est un œil', 'Nils miaule'; Question = 'Nils est-il content ?'; Said = 'Oui*' }
        # (the name in the middle of a list is one of them)
        @{ Language = 'pt'; Told = 'Rex, Rudi e Bello são cães', 'todos os cães latem'; Question = 'Rudi late?'; Said = 'Sim. Rudi late.*' }
        # (a word written as a name more often than as anything else: "Sara")
        @{ Language = 'pt'; Told = 'Sara acredita que Enzo é preto.'; Question = 'Sara acredita que Enzo é preto?'; Said = 'Sim.*' }
        # (where: the word that asks it learned where English says "where", the place told with the verb asked)
        @{ Language = 'nl'; Told = 'Rex slaapt in de tuin.'; Question = 'Waar slaapt Rex?'; Said = 'Rex slaapt in de tuin.*- Rex slaapt in de tuin*' }
        @{ Language = 'de'; Told = 'Rex schläft im Garten.'; Question = 'Wo schläft Rex?'; Said = 'Rex schläft im Garten.*' }
        @{ Language = 'es'; Told = 'Rex duerme en el jardín.'; Question = '¿Dónde duerme Rex?'; Said = 'Rex duerme en el jardín.*' }
        @{ Language = 'it'; Told = 'Rex dorme in giardino.'; Question = 'Dove dorme Rex?'; Said = 'Rex dorme in giardino.*' }
        @{ Language = 'pt'; Told = 'O Rex dorme no jardim.'; Question = 'Onde dorme o Rex?'; Said = 'O Rex dorme no jardim.*' }
        # (what: the word that asks it learned where English says "what", what was told done with the verb asked)
        @{ Language = 'nl'; Told = 'Rex eet vlees.'; Question = 'Wat eet Rex?'; Said = 'Rex eet vlees.*- Rex eet vlees*' }
        @{ Language = 'es'; Told = 'Rex come carne.'; Question = '¿Qué come Rex?'; Said = 'Rex come carne.*' }
        @{ Language = 'it'; Told = 'Rex mangia carne.'; Question = 'Cosa mangia Rex?'; Said = 'Rex mangia carne.*' }
        @{ Language = 'nl'; Told = 'Rex slaapt in de tuin.'; Question = 'Wat eet Rex?'; Said = 'Ik weet het niet.' }
        # (asked of what is mine, in the order each language may ask it)
        @{ Language = 'es'; Told = 'Mi perro es negro.'; Question = '¿Es negro mi perro?'; Said = 'Sí. Tu perro es negro.*' }
        @{ Language = 'es'; Told = 'Mi perro es negro.'; Question = '¿Es mi perro negro?'; Said = 'Sí. Tu perro es negro.*' }
        @{ Language = 'it'; Told = 'Il mio cane è nero.'; Question = 'Il mio cane è nero?'; Said = 'Sì. Il tuo cane è nero.*' }
        @{ Language = 'it'; Told = 'Il mio cane è nero.'; Question = 'È nero il mio cane?'; Said = 'Sì. Il tuo cane è nero.*' }
        @{ Language = 'pt'; Told = 'O meu cão é preto.'; Question = 'O meu cão é preto?'; Said = 'Sim. O teu cão é preto.*- O teu cão é preto*' }
        # (general knowledge: a kind asked of, reached through the dictionary of the language, said with its source)
        @{ Language = 'it'; Told = 'Rex è un cane.'; Question = 'Rex è un animale?'; Said = 'Sì. Rex è un animale.*- Rex è un cane.*cane -> animale (MultiWordNet*' }
        @{ Language = 'de'; Told = 'Rex ist ein Hund.'; Question = 'Ist Rex ein Tier?'; Said = 'Ja. Rex ist ein Tier.*OdeNet*' }
        @{ Language = 'nl'; Told = 'Rex is een hond.'; Question = 'Is Rex een dier?'; Said = 'Ja. Rex is een dier.*' }
        @{ Language = 'fr'; Told = 'Rex est un chien.'; Question = 'Rex est-il un animal ?'; Said = 'Oui : Rex est un animal.*« chien » est une sorte de « animal »*' }
        @{ Language = 'en'; Told = 'Rex is a dog.'; Question = 'Is Rex an animal?'; Said = 'Yes: Rex is an animal.*"dog" is a kind of "animal"*' }
        # (and never the other way: a dog is not said to be a cat)
        @{ Language = 'fr'; Told = 'Rex est un chien.'; Question = 'Rex est-il un chat ?'; Said = 'Je ne peux pas le conclure*' }
        # (a place never told is not made up)
        @{ Language = 'nl'; Told = 'Rex is een hond.'; Question = 'Waar slaapt Rex?'; Said = 'Ik weet het niet.' }
        # (a chat in Italian stays Italian: "dorme" is in its dictionary, not only in the texts of Portuguese)
        @{ Language = 'it'; Told = 'Rex dorme.'; Question = 'Rex dorme?'; Said = 'Sì.*' }
        # (how one is, told in the place of how that one was said to be, takes it back)
        @{ Language = 'fr'; Told = 'Rex est noir.', 'Non, Rex est blanc.'; Question = 'Rex est-il noir ?'; Said = 'Je ne peux pas le conclure*' }
        @{ Language = 'en'; Told = 'Rex is black.', 'Actually, Rex is white.'; Question = 'Is Rex black?'; Said = 'No*' }
        # (and what someone believes, told in the place of what that one was told to believe)
        @{ Language = 'fr'; Told = 'Alice croit que Rex est noir.', 'En fait, Alice croit que Rex est blanc.'; Question = 'Alice croit-elle que Rex est noir ?'; Said = 'Je ne peux pas le conclure*' }
        @{ Language = 'fr'; Told = 'Alice croit que Rex est noir.', 'En fait, Alice croit que Rex est blanc.'; Question = 'Alice croit-elle que Rex est blanc ?'; Said = 'Oui*' }
        @{ Language = 'de'; Told = 'Alice glaubt, dass Rex schwarz ist.', 'Nein, Alice glaubt, dass Rex weiß ist.'; Question = 'Glaubt Alice, dass Rex schwarz ist?'; Said = 'Ich weiß nicht.' }
        # (and anything told, read with the dictionary: "habite a Paris" takes back "habite a Lyon")
        @{ Language = 'fr'; Told = 'Ma sœur habite à Lyon.', 'Non, ma sœur habite à Paris.'; Question = 'Où habite ma sœur ?'; Said = "D'après ce qui m'a été dit dans cette conversation :*Votre sœur habite à Paris." }
        # (a rule told with "wenn", its verb before the one it is about after the comma)
        @{ Language = 'de'; Told = 'Wenn Rex bellt, ist Max wach.', 'Rex bellt.'; Question = 'Ist Max wach?'; Said = 'Ja. Max ist wach.*' }
        # (a rule told with "si" is forgotten when asked)
        @{ Language = 'fr'; Told = 'Si Rex aboie, Max est réveillé.', 'Oublie que si Rex aboie, Max est réveillé.', 'Rex aboie.'; Question = 'Max est-il réveillé ?'; Said = 'Je ne sais pas*' }
        @{ Language = 'de'; Told = 'Wenn Rex bellt, ist Max wach.', 'Vergiss, dass wenn Rex bellt, Max wach ist.', 'Rex bellt.'; Question = 'Ist Max wach?'; Said = 'Ich weiß nicht.' }
    ) {
        InModuleScope Lambek -Parameters @{ Told = $Told; Question = $Question; Language = $Language } {
            param($Told, $Question, $Language)
            Clear-LambekTold; $script:Told = $null
            $script:LanguageHint = $Language
            try {
                foreach ($sentence in $Told) { $null = New-LambekPlan -Text $sentence | ConvertTo-LambekAnswer }
                (New-LambekPlan -Text $Question | ConvertTo-LambekAnswer) -join ' '
            }
            finally { $script:LanguageHint = $null }
        } | Should -BeLike $Said
    }
}
