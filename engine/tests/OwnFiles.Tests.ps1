# The files of the user, said the way people say them: a name right after its noun, a file with no folder, "my CV", what
# "them" stands for. Lambek works here only in the folder given to it, as it does for a user

BeforeAll {
    $script:open = $env:LAMBEK_ACCESS
    $script:before = $env:LAMBEK_DATA
    $env:LAMBEK_ACCESS = $null
    $env:LAMBEK_DATA = Join-Path $TestDrive 'data'
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force
    foreach ($name in 'files', 'code', 'audit', 'system') { Import-LambekPack -Path "$PSScriptRoot/../../dsl/$name" | Out-Null }

    $root = Join-Path $TestDrive 'given'
    foreach ($folder in 'cours', 'cours/notes', 'paquets', 'copies') { New-Item -ItemType Directory -Path (Join-Path $root $folder) -Force | Out-Null }
    foreach ($file in 'cours/chapitre1.docx', 'cours/chapitre2.docx', 'cv.pdf', 'paquets/setup.exe', 'paquets/facture.pdf', 'copies/facture.pdf', 'photo.jpg') {
        Set-Content -LiteralPath (Join-Path $root $file) -Value $file
    }
    Grant-LambekAccess -Path $root -Confirm:$false | Out-Null
    $at = { param($name) Join-Path $root $name }
}

AfterAll {
    $env:LAMBEK_ACCESS = $script:open
    $env:LAMBEK_DATA = $script:before
}

Describe 'A name said right after its noun' {
    It 'is the name of what is created: <Text>' -ForEach @(
        @{ Text = 'crée un dossier vacances dans {0}'; Name = 'vacances' }
        @{ Text = 'create a folder holidays in {0}'; Name = 'holidays' }
        @{ Text = 'maak een map werk in {0}'; Name = 'werk' }
    ) {
        $plan = New-LambekPlan ($Text -f $root)
        $plan.Status | Should -Be 'Ready'
        $plan.Steps[0].Action | Should -Be 'files.create'
        $plan.Steps[0].Parameters['Name'] | Should -Be $Name
        $plan.Steps[0].Parameters['Parent'] | Should -Be $root
    }

    It 'asks in which folder, not which name, when the name alone is said' {
        $plan = New-LambekPlan 'crée un dossier vacances'
        $plan.Status | Should -Be 'NeedsInput'
        $plan.Steps[0].Questions | Should -Be @('Dans quel dossier ?')
    }

    It 'makes a folder with a file in it in two steps' {
        $plan = New-LambekPlan "crée un dossier essai avec dedans un fichier plan.md dans $root"
        $plan.Status | Should -Be 'Ready'
        @($plan.Steps.Action) | Should -Be @('files.create', 'files.create')
        $plan.Steps[1].Parameters['Name'] | Should -Be 'plan.md'
        $plan.Steps[1].Parameters['Parent'] | Should -Be (& $at 'essai')
    }

    It 'is a folder that is there, found by its name: <Text>' -ForEach @(
        @{ Text = 'liste les fichiers dans le dossier cours' }
        @{ Text = 'list the files in the folder cours' }
        @{ Text = 'list the files in the cours folder' }
        @{ Text = 'toon de bestanden in de cours map' }
        @{ Text = 'what is in the cours folder?' }
    ) {
        $plan = New-LambekPlan $Text
        $plan.Status | Should -Be 'Ready'
        $plan.Steps[0].Parameters['Path'] | Should -Be (& $at 'cours')
    }
}

Describe 'A folder Lambek does not know' {
    It 'is asked for, never answered with the files of every folder: <Text>' -ForEach @(
        @{ Text = 'show the files in the zork folder'; Question = 'In which folder?' }
        @{ Text = 'show the files in the folder zork'; Question = 'In which folder?' }
        @{ Text = 'montre les fichiers du dossier zork'; Question = 'Dans quel dossier ?' }
        @{ Text = 'show the files in the temp folder'; Question = 'In which folder?' }
    ) {
        $plan = New-LambekPlan $Text
        $plan.Status | Should -Be 'NeedsInput'
        $plan.Steps[0].Questions | Should -Be @($Question)
    }
}

Describe 'What a place holds' {
    It 'is its files: <Text>' -ForEach @(
        @{ Text = 'what is in {0}?' }
        @{ Text = 'what do I have in {0}?' }
        @{ Text = "qu'est-ce qu'il y a dans {0} ?" }
        @{ Text = "qu'y a-t-il dans {0} ?" }
        @{ Text = 'il y a quoi dans {0} ?' }
        @{ Text = 'wat staat er in {0}?' }
        @{ Text = 'was ist in {0}?' }
    ) {
        $plan = New-LambekPlan ($Text -f $root)
        $plan.Status | Should -Be 'Ready'
        $plan.Steps[0].Action | Should -Be 'files.list'
        $plan.Steps[0].Parameters['Path'] | Should -Be $root
    }

    It 'is not what another question asks: <Text>' -ForEach @(
        @{ Text = 'who is in {0}?' }
        @{ Text = 'what is not in {0}?' }
        @{ Text = 'what was in {0}?' }
        @{ Text = 'what can I do in {0}?' }
        @{ Text = 'what should I delete in {0}?' }
        @{ Text = "qu'est-ce que tu fais dans {0} ?" }
    ) {
        (New-LambekPlan ($Text -f $root)).Status | Should -Not -Be 'Ready'
    }
}

Describe 'A file said without its folder' {
    It 'is where it was found' {
        $plan = New-LambekPlan 'supprime setup.exe'
        $plan.Status | Should -Be 'Ready'
        $plan.Steps[0].Parameters['Path'] | Should -Be (& $at 'paquets')
        $plan.Steps[0].Parameters['Name'] | Should -Be 'setup.exe'
    }

    It 'is asked for, with the places, when it is in several' {
        $plan = New-LambekPlan 'supprime facture.pdf'
        $plan.Status | Should -Be 'NeedsInput'
        "$($plan.Steps[0].Questions)" | Should -BeLike "*$(& $at 'copies')*"
        "$($plan.Steps[0].Questions)" | Should -BeLike "*$(& $at 'paquets')*"
    }

    It 'is never guessed when it is nowhere' {
        (New-LambekPlan 'supprime absent.txt').Status | Should -Be 'NeedsInput'
    }
}

Describe 'What the user has' {
    It 'is looked for: <Text>' -ForEach @(
        @{ Text = 'cherche mon cv' }
        @{ Text = 'où est mon cv ?' }
    ) {
        $plan = New-LambekPlan $Text
        $plan.Status | Should -Be 'Ready'
        $plan.Steps[0].Action | Should -Be 'files.list'
        $plan.Steps[0].Parameters['Name'] | Should -Be 'cv'
    }

    It 'is counted by its list: <Text>' -ForEach @(
        @{ Text = "combien de fichiers j'ai ?" }
        @{ Text = "j'ai combien de photos ?" }
        @{ Text = 'how many files do I have?' }
    ) {
        $plan = New-LambekPlan $Text
        $plan.Status | Should -Be 'Ready'
        $plan.Steps[0].Action | Should -Be 'files.list'
    }
}

Describe 'What "them" stands for' {
    It 'is the files just listed, in the folder Lambek was given, never an older file' {
        $older = New-LambekPlan 'supprime setup.exe'
        $listed = (Resolve-LambekFollowUp -Plan $older -Text 'montre les pdf').Plan
        $plan = (Resolve-LambekFollowUp -Plan $listed -Text 'supprime-les').Plan
        $plan.Steps[0].Action | Should -Be 'files.delete'
        $plan.Steps[0].Parameters['Path'] | Should -Be $root
        $plan.Steps[0].Parameters['Extension'] | Should -Be '.pdf'
        $plan.Steps[0].Parameters.Contains('Name') | Should -BeFalse
    }

    It 'is the one file found by a part of its name' {
        $plan = (Resolve-LambekFollowUp -Plan (New-LambekPlan 'cherche le fichier cv') -Text 'renomme-le en mon-cv.pdf').Plan
        $plan.Status | Should -Be 'Ready'
        $plan.Steps[0].Parameters['Name'] | Should -Be (& $at 'cv.pdf')
        $plan.Steps[0].Parameters['NewName'] | Should -Be 'mon-cv.pdf'
    }
}

Describe 'What "it" stands for after an order' {
    It 'is the one file the answer named: <First>, <Then>, <It>' -ForEach @(
        @{ First = 'montre les fichiers de {0}'; Then = 'le plus gros'; It = 'supprime-le'; Order = 'largest' }
        @{ First = 'show me the files in {0}'; Then = 'the newest'; It = 'delete it'; Order = 'newest' }
    ) {
        $listed = (Resolve-LambekFollowUp -Plan (New-LambekPlan ($First -f $root)) -Text $Then).Plan
        $plan = (Resolve-LambekFollowUp -Plan $listed -Text $It).Plan
        $plan.Status | Should -Be 'Ready'
        $plan.Steps[0].Action | Should -Be 'files.delete'
        $plan.Steps[0].Parameters['Order'] | Should -Be $Order
        $plan.Steps[0].Parameters['Count'] | Should -Be 1
    }
}

Describe 'A folder with no file in it' {
    It 'is said so, and that folders are not deleted' {
        $empty = Join-Path $root 'vide'
        New-Item -ItemType Directory -Path $empty -Force | Out-Null
        $plan = New-LambekPlan "supprime les fichiers de $empty"
        ConvertTo-LambekAnswer -Plan $plan -Simulation (Invoke-LambekPlan -Plan $plan -Simulate) -Brief | Should -BeLike "Il n'y a aucun fichier dans $empty.*pas les dossiers."
    }
}

Describe 'A message after a plan' {
    It 'is a calculation, never a value of the plan: <Text>' -ForEach @(
        @{ Text = '12 x 13'; Answer = '12 × 13 = 156' }
        @{ Text = 'racine carrée de 144'; Answer = '√144 = 12' }
    ) {
        $plan = New-LambekPlan 'montre les pdf'
        $turn = Resolve-LambekFollowUp -Plan $plan -Text $Text
        $turn.Answer | Should -Be $Answer
        $turn.Plan | Should -Be $plan
    }

    It 'that creates something else is a new order, even when it lacks its folder' {
        $made = New-LambekPlan "crée un dossier vacances dans $root"
        $turn = Resolve-LambekFollowUp -Plan $made -Text 'crée un fichier plan.md'
        $turn.Plan.Steps[0].Parameters['Kind'] | Should -Be 'File'
        $turn.Plan.Status | Should -Be 'NeedsInput'
    }
}

Describe 'Words joined by a sign' {
    It 'are all read: <Text>' -ForEach @(
        @{ Text = 'supprime les images/videos dans {0}'; Kinds = 'image', 'video' }
        @{ Text = 'delete the images+videos in {0}'; Kinds = 'image', 'video' }
        @{ Text = 'supprime les images/videos/musiques dans {0}'; Kinds = 'image', 'video', 'audio' }
    ) {
        $plan = New-LambekPlan ($Text -f $root)
        $plan.Status | Should -Be 'Ready'
        $plan.Steps[0].Parameters['Kind'] | Should -Be $Kinds
    }

    It 'are asked about when they are not known, and nothing is deleted without them: <Text>' -ForEach @(
        @{ Text = 'supprime les trucs/machins dans {0}' }
        @{ Text = 'supprime les a/b dans {0}' }
    ) {
        (New-LambekPlan ($Text -f $root)).Status | Should -Be 'NeedsInput'
    }
}

Describe 'A folder of the user and what is in it' {
    It 'is a path: <Text>' -ForEach @(
        @{ Text = 'liste les fichiers dans Documents/cours'; In = 'Documents'; Rest = 'cours' }
        @{ Text = 'list the files in Downloads/old stuff'; In = 'Downloads'; Rest = 'old' }
    ) {
        $separator = [IO.Path]::DirectorySeparatorChar
        $folder = & (Get-Module Lambek) { param($name) Expand-LambekPath -Text $name } $In
        "$((New-LambekPlan $Text).Steps[0].Parameters['Path'])" | Should -BeLike "$folder$separator$Rest*"
    }
}

Describe 'Words a reading cannot use' {
    It 'are said with what it found, never passed over in silence: <Text>' -ForEach @(
        @{ Text = 'show the files modified today in {0}'; Words = 'modified, today' }
        @{ Text = 'list the blue files in {0}'; Words = 'blue' }
        @{ Text = 'affiche les fichiers modifiés cette semaine dans {0}'; Words = 'modifiés, semaine' }
        @{ Text = 'which files take the most space in {0}?'; Words = '' }
        @{ Text = 'sais-tu lister les fichiers dans {0} ?'; Words = '' }
    ) {
        $plan = New-LambekPlan ($Text -f $root)
        $plan.Steps[0].Action | Should -Be 'files.list'
        ($plan.Steps[0].Ignored -join ', ') | Should -Be $Words
        $answer = "$(ConvertTo-LambekAnswer -Plan $plan -Execution (Invoke-LambekPlan -Plan $plan -AuditPath (Join-Path $TestDrive 'audit.jsonl')) -Brief)"
        if ($Words) { $answer | Should -BeLike "*$Words*" }
    }
}

Describe 'The examples of the home page' {
    It 'all work as they are, in every language' {
        $languages = @{}
        foreach ($name in 'files', 'code', 'audit', 'system') {
            $folder = "$PSScriptRoot/../../dsl/$name"
            $category = (Get-Content -LiteralPath "$folder/pack.json" -Raw | ConvertFrom-Json -AsHashtable).Category
            foreach ($language in $category.Keys) { $languages["$name $language"] = $category[$language].Examples }
            foreach ($file in Get-ChildItem -Path "$folder/languages" -Filter '*.json' -ErrorAction SilentlyContinue) {
                $texts = (Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json -AsHashtable)['Category']
                if ($texts) { $languages["$name $($file.BaseName)"] = $texts.Examples }
            }
        }
        $wrong = @(foreach ($key in $languages.Keys) {
                foreach ($example in $languages[$key]) {
                    if ($example -cmatch '^\p{Ll}') { "$example (no capital)" }
                    # (asked as the app asks it)
                    $line = @{ id = 1; method = 'ask'; params = @{ text = $example } } | ConvertTo-Json -Compress
                    $json = & (Get-Module Lambek) { param($line, $audit) Invoke-LambekHostRequest -Line $line -AuditPath $audit } $line (Join-Path $TestDrive 'audit.jsonl')
                    if (($json | ConvertFrom-Json).result.status -ne 'Ready') { $example }
                }
            })
        $wrong | Should -BeNullOrEmpty
    }
}

Describe 'A value given to "what does this word mean here?"' {
    BeforeAll {
        function Get-Reply {
            param([string] $First, [string] $Then)
            Resolve-LambekFollowUp -Plan (New-LambekPlan $First) -Text $Then
        }
    }

    It 'takes the place of the word, and no word is learned to mean "a path"' {
        $reply = Get-Reply 'affiche moi les fichiers dans Zork' "dans $(& $at 'cours')"
        $reply.Plan.Status | Should -Be 'Ready'
        $reply.Plan.Steps[0].Parameters['Path'] | Should -Be (& $at 'cours')
        @(Get-LambekWord | Where-Object Meaning -Like '_*_').Count | Should -Be 0
        { Add-LambekWord -Word 'zork' -Meaning '_path_' -Language 'fr' } | Should -Throw
    }

    It 'is not stopped by such a word kept by an earlier version' {
        InModuleScope Lambek { $script:LearnedWords = $null; $script:LexiconCache.Clear(); $script:ActionIndexCache.Clear() }
        $kept = InModuleScope Lambek { $script:LearnedPath }
        New-Item -ItemType Directory -Path (Split-Path $kept) -Force | Out-Null
        Set-Content -LiteralPath $kept -Value '{ "fr": { "zork": "_path_" } }'
        try { { New-LambekPlan 'affiche moi les fichiers dans Zork' } | Should -Not -Throw }
        finally {
            Remove-Item -LiteralPath $kept
            InModuleScope Lambek { $script:LearnedWords = $null; $script:LexiconCache.Clear(); $script:ActionIndexCache.Clear() }
        }
    }

    It 'says nothing of a word that means all of them: <Text>' -ForEach @(
        @{ Text = 'affiche moi tout les fichiers' }
        @{ Text = 'show me all the files' }
        @{ Text = 'toon alle bestanden' }
    ) {
        $plan = New-LambekPlan $Text
        $plan.Status | Should -Be 'Ready'
        @($plan.Steps[0].Ignored).Count | Should -Be 0
    }
}
