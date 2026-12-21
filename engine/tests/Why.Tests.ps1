BeforeAll {
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force
    Import-LambekPack -Path "$PSScriptRoot/../../dsl/files" | Out-Null
    Import-LambekPack -Path "$PSScriptRoot/../../dsl/code" | Out-Null

    function Ask {
        param([string] $Text)
        New-LambekPlan $Text | ConvertTo-LambekAnswer
    }
    function Tell {
        param([string[]] $Text)
        foreach ($line in $Text) { New-LambekPlan $line | Out-Null }
    }
}

Describe 'Why: what explains a thing told' {

    BeforeEach {
        & (Get-Module Lambek) { Clear-LambekTold; $script:Told = $null; $script:Incognito = $false; $script:Now = [datetime] '2026-10-06 10:00' }
    }
    AfterAll {
        & (Get-Module Lambek) { Clear-LambekTold; $script:Told = $null; $script:Now = $null }
    }

    It 'says what a thing told follows from, when the condition of a rule told holds' {
        Tell "s'il pleut, je prends le bus", 'je prends le bus', 'il pleut'
        Ask 'pourquoi est-ce que je prends le bus ?' | Should -Be (@(
                "Je le déduis de ce que vous m'avez dit :"
                "- S'il pleut, vous prenez le bus."
                '- Il pleut.'
            ) -join "`n")
    }

    It 'gives the explanations it could have, the one that explains the most first' {
        Tell "s'il pleut, la route est mouillée", "si l'arrosage marche, la route est mouillée", "s'il pleut, les toits sont mouillés", 'les toits sont mouillés', 'la route est mouillée'
        Ask 'pourquoi la route est mouillée ?' | Should -Be (@(
                "Vous ne m'avez pas dit pourquoi. Je vois 2 explications possibles, en commençant par celle qui explique le plus de choses :"
                "- peut-être parce qu'il pleut (vous m'avez dit : S'il pleut, la route est mouillée)"
                '  cela expliquerait aussi : les toits sont mouillés'
                "- peut-être parce que l'arrosage marche (vous m'avez dit : Si l'arrosage marche, la route est mouillée)"
            ) -join "`n")
    }

    It 'leaves out what was told false, and asks what would check what is left' {
        Tell "s'il pleut, la route est mouillée", "si l'arrosage marche, la route est mouillée", "s'il pleut, mon parapluie est mouillé", "l'arrosage ne marche pas", 'la route est mouillée'
        Ask 'pourquoi la route est-elle mouillée ?' | Should -Be (@(
                "Vous ne m'avez pas dit pourquoi. Je vois une explication possible :"
                "- peut-être parce qu'il pleut (vous m'avez dit : S'il pleut, la route est mouillée)"
                "- pas parce que l'arrosage marche : vous m'avez dit le contraire."
                'Pour le vérifier : est-ce que votre parapluie est mouillé ?'
                "Si non, ce n'est pas parce qu'il pleut."
            ) -join "`n")
    }

    It 'asks the question that tells two explanations apart' {
        Tell "s'il pleut, la route est mouillée", "si l'arrosage marche, la route est mouillée", "s'il pleut, mon parapluie est mouillé", 'la route est mouillée'
        $lines = @((Ask 'pourquoi la route est mouillée ?') -split "`n")
        $lines | Should -Contain 'Une question les départagerait : est-ce que votre parapluie est mouillé ?'
        $lines[-1] | Should -Be "Si non, ce n'est pas parce qu'il pleut."
    }

    It 'explains in English too' {
        Tell 'if it rains, the road is wet', 'if the sprinkler works, the road is wet', 'the road is wet'
        Ask 'why is the road wet?' | Should -Be (@(
                'You did not tell me why. 2 explanations could fit, starting with the one that explains the most:'
                '- maybe because it rains (you told me: If it rains, the road is wet)'
                '- maybe because the sprinkler works (you told me: If the sprinkler works, the road is wet)'
            ) -join "`n")
    }

    It 'explains with a rule about every one, then says it follows once told' {
        Tell 'tous les chats sont noirs', 'Minou est noir'
        Ask 'pourquoi Minou est noir ?' | Should -Be (@(
                "Vous ne m'avez pas dit pourquoi. Je vois une explication possible :"
                "- peut-être parce que Minou est un chat (vous m'avez dit : Tous les chats sont noirs)"
            ) -join "`n")
        Tell 'Minou est un chat'
        Ask 'pourquoi Minou est-il noir ?' | Should -Be (@(
                "Je le déduis de ce que vous m'avez dit :"
                '- Tous les chats sont noirs.'
                '- Minou est un chat.'
            ) -join "`n")
    }

    It 'never invents a cause' {
        Tell 'la route est mouillée'
        Ask 'pourquoi la route est mouillée ?' | Should -Not -BeLike '*peut-être*'
    }

    It 'says a participle after être as it was told' {
        Ask 'la route est mouillée' | Should -Be "C'est noté. La route est mouillée. Je m'en souviendrai."
    }
}

Describe 'Why: the weakest link of an answer' {

    BeforeEach {
        & (Get-Module Lambek) { Clear-LambekTold; $script:Told = $null; $script:Incognito = $false; $script:Now = [datetime] '2026-10-06 10:00' }
        # (how often each source was right, set here, not read from Data/trust.json, which changes with the benches)
        & (Get-Module Lambek) {
            $script:SourceTrust = @{
                'dictionary|*' = [pscustomobject]@{ Right = 40; Wrong = 0 }
                'read|Wikidata' = [pscustomobject]@{ Right = 5; Wrong = 0 }
                'read|*' = [pscustomobject]@{ Right = 5; Wrong = 0 }
            }
        }
    }
    AfterAll {
        & (Get-Module Lambek) { Clear-LambekTold; $script:Told = $null; $script:Now = $null; $script:SourceTrust = $null }
    }

    It 'takes what was told, worked out or supposed as sure: nothing there can be wrong about the world' {
        $trust = InModuleScope Lambek {
            Get-LambekProofTrust -Sources @(
                [pscustomobject]@{ Kind = 'told'; Name = 'here' }
                [pscustomobject]@{ Kind = 'calculation'; Name = '' }
                [pscustomobject]@{ Kind = 'assumed'; Name = '' })
        }
        $trust.Given | Should -BeTrue
        $trust.Trust | Should -Be 1.0
    }

    It 'is as sure as its least sure source, smoothed by Laplace' {
        $trust = InModuleScope Lambek {
            Get-LambekProofTrust -Sources @(
                [pscustomobject]@{ Kind = 'told'; Name = 'here' }
                [pscustomobject]@{ Kind = 'dictionary'; Name = 'WOLF 1.0b' }
                [pscustomobject]@{ Kind = 'read'; Name = 'Wikidata' })
        }
        $trust.Given | Should -BeFalse
        $trust.Weakest.Kind | Should -Be 'read'
        $trust.Trust | Should -Be (6.0 / 7.0)
    }

    It 'takes a source never checked as one half sure, and it is the weakest of two as sure' {
        $trust = InModuleScope Lambek {
            $script:SourceTrust['dictionary|*'] = [pscustomobject]@{ Right = 1; Wrong = 1 }
            Get-LambekProofTrust -Sources @([pscustomobject]@{ Kind = 'dictionary'; Name = 'WOLF 1.0b' }, [pscustomobject]@{ Kind = 'words'; Name = '' })
        }
        $trust.Trust | Should -Be 0.5
        $trust.Weakest.Kind | Should -Be 'words'
        $trust.Weakest.Checked | Should -Be 0
    }

    It 'keeps where a thing was read, by whom and the day, for each thing an answer rests on' {
        $sources = @(InModuleScope Lambek { Get-LambekProofSource -Read @([pscustomobject]@{ Source = 'Wikidata'; Day = '2026-10-18'; Line = 'La capitale de la France est Paris.'; Id = 'Q142' }) })
        $sources.Count | Should -Be 1
        $sources[0].Kind | Should -Be 'read'
        $sources[0].Name | Should -Be 'Wikidata'
        $sources[0].Id | Should -Be 'Q142'
        $sources[0].Day | Should -Be '2026-10-18'
    }

    It 'says last, when asked why, the least sure thing an answer rests on and how often it was right' {
        Tell 'Minou est un chat'
        Ask 'Minou est-il un animal ?' | Should -BeLike 'Oui*'
        $lines = @((Ask 'pourquoi ?') -split "`n")
        $lines[-1] | Should -BeLike "Le point le moins sûr, c'est ce que dit le dictionnaire (*) : exact dans 40 cas sur 40 que j'ai vérifiés."
        $lines | Should -Contain '- Minou est un chat.'
    }

    It 'says it in English too' {
        Tell 'Tom is a cat'
        Ask 'is Tom an animal?' | Should -BeLike 'Yes*'
        @((Ask 'why?') -split "`n")[-1] | Should -BeLike 'The least sure part is what the dictionary (*) says: right in 40 of the 40 cases I checked.'
    }

    It 'adds nothing when the answer rests on what was told alone' {
        Tell 'tous les hommes sont mortels', 'Socrate est un homme'
        Ask 'Socrate est-il mortel ?' | Out-Null
        Ask 'pourquoi ?' | Should -Not -BeLike '*moins sûr*'
    }

    It 'does not say what rests on a source wrong more often than right, and names it instead' {
        & (Get-Module Lambek) { $script:SourceTrust['dictionary|*'] = [pscustomobject]@{ Right = 1; Wrong = 3 } }
        Tell 'Minou est un chat'
        Ask 'Minou est-il un animal ?' | Should -BeLike "Je ne sais pas : cela reposerait sur ce que dit le dictionnaire (*), et ce n'est pas assez sûr (exact dans seulement 1 cas sur 4 que j'ai vérifiés)."
        # (and nothing is kept for a "pourquoi ?")
        Ask 'pourquoi ?' | Should -Not -BeLike '*Minou est un chat*'
    }
}
