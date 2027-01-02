BeforeAll {
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force
    Import-LambekPack -Path "$PSScriptRoot/../../dsl/files" | Out-Null
}

Describe 'One file, but which one' {

    BeforeEach {
        $root = Join-Path $TestDrive ([guid]::NewGuid().ToString())
        New-Item -Path $root -ItemType Directory -Force | Out-Null
        'a' | Set-Content -LiteralPath (Join-Path $root 'a.jpg')
        'n' | Set-Content -LiteralPath (Join-Path $root 'notes.txt')
    }

    It 'goes ahead when the folder holds only one such file' {
        $plan = New-LambekPlan "deplace mon image qui est dans ""$root"" vers C:\Out"
        $plan.Status | Should -Be 'Ready'
    }

    It 'asks which one when the folder holds several: <Text>' -ForEach @(
        @{ Text = 'deplace mon image qui est dans "{0}" vers C:\Out'; Question = 'Quel fichier exactement ? Donnez son nom, ou dites le plus récent, ancien, gros ou petit.' }
        @{ Text = 'delete the picture in "{0}"'; Question = 'Which file exactly? Give its name, or say the newest, oldest, largest or smallest.' }
    ) {
        'b' | Set-Content -LiteralPath (Join-Path $root 'b.png')
        $plan = New-LambekPlan ($Text -f $root)
        $plan.Status | Should -Be 'NeedsInput'
        $plan.Steps[0].Questions | Should -Contain $Question
    }

    It 'does not ask with a plural, an order, a name or "all": <Text>' -ForEach @(
        @{ Text = 'deplace les images de "{0}" vers C:\Out' }
        @{ Text = 'deplace l image la plus récente de "{0}" vers C:\Out' }
        @{ Text = 'deplace le fichier a.jpg de "{0}" vers C:\Out' }
        @{ Text = 'deplace toutes mes images de "{0}" vers C:\Out' }
    ) {
        'b' | Set-Content -LiteralPath (Join-Path $root 'b.png')
        (New-LambekPlan ($Text -f $root)).Status | Should -Be 'Ready'
    }

    It 'reads the reply: <Reply>' -ForEach @(
        @{ Reply = 'la plus récente'; Name = 'Count'; Value = 1 }
        @{ Reply = 'the newest'; Name = 'Order'; Value = 'newest' }
        @{ Reply = 'b.png'; Name = 'Name'; Value = 'b.png' }
        @{ Reply = 'les 2 plus grosses'; Name = 'Count'; Value = 2 }
        @{ Reply = 'toutes'; Name = 'Kind'; Value = 'image' }
    ) {
        'b' | Set-Content -LiteralPath (Join-Path $root 'b.png')
        $plan = New-LambekPlan "deplace mon image qui est dans ""$root"" vers C:\Out"
        $reply = Resolve-LambekFollowUp -Plan $plan -Text $Reply
        $reply.Kind | Should -Be 'edit'
        $reply.Plan.Status | Should -Be 'Ready'
        $reply.Plan.Steps[0].Parameters[$Name] | Should -Be $Value
    }

    It 'keeps asking which file once the folder is given, and never takes the folder whole' {
        'b' | Set-Content -LiteralPath (Join-Path $root 'b.png')
        $plan = (Resolve-LambekFollowUp -Plan (New-LambekPlan 'supprime un fichier') -Text """$root""").Plan
        $plan.Status | Should -Be 'NeedsInput'
        $plan.Steps[0].Parameters['Path'] | Should -Be $root
        $plan.Steps[0].Questions | Should -Be @('Quel fichier exactement ? Donnez son nom, ou dites le plus récent, ancien, gros ou petit.')
        $named = (Resolve-LambekFollowUp -Plan $plan -Text 'b.png').Plan
        $named.Status | Should -Be 'Ready'
        $named.Steps[0].Parameters['Name'] | Should -Be 'b.png'
        (Resolve-LambekFollowUp -Plan $plan -Text 'tous').Plan.Status | Should -Be 'Ready'
    }

    It 'reads another order as an order, never as "all of them": <Reply>' -ForEach @(
        @{ Text = 'supprime un fichier'; Reply = 'affiche moi tout fichiers que jai dans documents' }
        @{ Text = 'delete a file'; Reply = 'affiche moi tous les fichiers que j ai dans documents' }
        @{ Text = 'delete a file'; Reply = 'affiche moi tout fichiers que jai dans documents' }
        @{ Text = 'supprime un fichier'; Reply = 'liste tous les fichiers de C:\Temp' }
        @{ Text = 'supprime un fichier'; Reply = 'show me all the files in C:\Temp' }
    ) {
        $turn = Resolve-LambekFollowUp -Plan (New-LambekPlan $Text) -Text $Reply
        $turn.Kind | Should -Be 'new'
        $turn.Plan.Steps[0].Action | Should -Be 'files.list'
    }

    It 'takes no small word for a folder or a name: <Reply>' -ForEach @(
        @{ Text = 'supprime un fichier'; Reply = 'oui' }
        @{ Text = 'supprime un fichier'; Reply = 'tout' }
        @{ Text = 'supprime un fichier'; Reply = 'non' }
        @{ Text = 'delete a file'; Reply = 'explique' }
        @{ Text = 'supprime un fichier'; Reply = 'nein' }
        @{ Text = 'delete a file'; Reply = 'yes' }
        @{ Text = 'renomme un fichier'; Reply = 'ok' }
        @{ Text = 'supprime un fichier'; Reply = '??' }
        @{ Text = 'supprime un fichier'; Reply = '...' }
    ) {
        $turn = Resolve-LambekFollowUp -Plan (New-LambekPlan $Text) -Text $Reply
        $turn.Plan.Status | Should -Be 'NeedsInput'
        @($turn.Plan.Steps | ForEach-Object { $_.Parameters.Values }).Count | Should -Be 0
    }

    It 'takes a drive for a folder, and "all but" for an answer to which file' {
        $asked = New-LambekPlan 'supprime un fichier'
        (Resolve-LambekFollowUp -Plan $asked -Text 'T:\').Plan.Steps[0].Parameters['Path'] | Should -Be 'T:\'
        $spared = (Resolve-LambekFollowUp -Plan $asked -Text 'tous sauf les pdf').Plan
        $spared.Steps[0].Questions | Should -Be @('Dans quel dossier ?')
    }

    It 'says one file among the kind' {
        $plan = New-LambekPlan "deplace l image la plus récente de ""$root"" vers C:\Out"
        (ConvertTo-LambekAnswer -Plan $plan).Split("`n")[0] | Should -Be "Je vais déplacer le fichier le plus récent parmi les images de $root vers C:\Out."
    }
}

Describe 'Files left from an older version' {

    It 'refuses to load when a function is in two files' {
        $copy = Join-Path $TestDrive 'Lambek'
        Copy-Item -Path "$PSScriptRoot/../Lambek" -Destination $copy -Recurse
        'function ConvertFrom-LambekLogic { }' | Set-Content -LiteralPath (Join-Path $copy 'Private/LambekLogic.ps1')
        { Import-Module (Join-Path $copy 'Lambek.psd1') -Force -ErrorAction Stop } | Should -Throw '*ConvertFrom-LambekLogic*older version*'
        Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force
    }
}
