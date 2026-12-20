BeforeAll {
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force
    Import-LambekPack -Path "$PSScriptRoot/../../dsl/files" | Out-Null

    $module = Get-Module Lambek
    $saved = & $module { $script:Inventory.Path }
    $inventory = Join-Path $TestDrive 'servers.psd1'
    Copy-Item -LiteralPath "$PSScriptRoot/../../servers.example.psd1" -Destination $inventory
    & $module { param($path) $script:Inventory.Path = $path } $inventory
}

AfterAll {
    & $module { param($path) $script:Inventory.Path = $path } $saved
    & $module { $script:LanguageHint = $null }
}

Describe 'Get-LambekDoubt' {

    It 'finds "<Word>" as it was typed, and the request without it' -ForEach @(
        @{ Language = 'fr'; Text = 'supprime peut-être les fichiers .log dans C:\Logs'; Word = 'peut-être'; Without = 'supprime les fichiers .log dans C:\Logs' }
        @{ Language = 'fr'; Text = 'Peut-Être supprime les fichiers .log dans C:\Logs'; Word = 'Peut-Être'; Without = 'supprime les fichiers .log dans C:\Logs' }
        @{ Language = 'fr'; Text = 'supprime peut etre les fichiers .log dans C:\Logs'; Word = 'peut etre'; Without = 'supprime les fichiers .log dans C:\Logs' }
        @{ Language = 'en'; Text = 'delete the .log files in C:\Logs, maybe'; Word = 'maybe'; Without = 'delete the .log files in C:\Logs' }
        @{ Language = 'en'; Text = 'Perhaps, delete the .log files in C:\Logs'; Word = 'Perhaps'; Without = 'delete the .log files in C:\Logs' }
        @{ Language = 'de'; Text = 'lösche vielleicht die .log Dateien in C:\Logs'; Word = 'vielleicht'; Without = 'lösche die .log Dateien in C:\Logs' }
        @{ Language = 'es'; Text = 'borra quizás los archivos .log en C:\Logs'; Word = 'quizás'; Without = 'borra los archivos .log en C:\Logs' }
        @{ Language = 'es'; Text = 'borra tal vez los archivos .log en C:\Logs'; Word = 'tal vez'; Without = 'borra los archivos .log en C:\Logs' }
    ) {
        $doubt = & $module { param($t, $l) Get-LambekDoubt -Text $t -Language $l } $Text $Language
        $doubt.Word | Should -BeExactly $Word
        $doubt.Without | Should -BeExactly $Without
    }

    It 'finds none in a word that only holds one ("Forsell", "maybelline")' {
        & $module { Get-LambekDoubt -Text 'delete the maybelline files in C:\Forsell' -Language en } | Should -BeNullOrEmpty
    }
}

Describe 'An unsure change is never made' {

    It 'asks before "<Text>"' -ForEach @(
        @{ Text = 'supprime peut-être les fichiers .log dans C:\Logs'; Word = 'peut-être' }
        @{ Text = 'supprime probablement les fichiers .log dans C:\Logs'; Word = 'probablement' }
        @{ Text = 'maybe delete the .log files in C:\Logs'; Word = 'maybe' }
        @{ Text = 'vielleicht lösche die .log Dateien in C:\Logs'; Word = 'vielleicht' }
        @{ Text = 'elimina tal vez los archivos .log en C:\Logs'; Word = 'tal vez' }
        @{ Text = 'cancella forse i file .log in C:\Logs'; Word = 'forse' }
        @{ Text = 'apaga talvez os ficheiros .log em C:\Logs'; Word = 'talvez' }
    ) {
        $plan = New-LambekPlan -Text $Text
        $plan.Status | Should -Be 'NeedsInput'
        $step = @($plan.Steps | Where-Object Action)[0]
        $step.Status | Should -Be 'NeedsInput'
        $step.Doubt.Word | Should -BeExactly $Word
        $step.Questions[0] | Should -BeLike "*$Word*"
    }

    It 'says the question as it is, with no "detail missing" before it' {
        $answer = New-LambekPlan -Text 'supprime peut-être les fichiers .log dans C:\Logs' | ConvertTo-LambekAnswer -Brief
        $answer | Should -BeExactly "Vous avez écrit « peut-être » : Lambek n'agit pas sur une demande incertaine. Doit-il le faire ?"
    }

    It 'still reads: a listing changes nothing' {
        (New-LambekPlan -Text 'liste peut-être les fichiers dans C:\Logs').Status | Should -Be 'Ready'
    }

    It 'asks on a server too, and writes no script for it' {
        $plan = New-LambekPlan -Text 'supprime peut-être les fichiers .log dans /srv/lambek-lab sur LNX01'
        $plan.Status | Should -Be 'NeedsInput'
        @($plan.Steps | Where-Object Action)[0].Doubt.Word | Should -BeExactly 'peut-être'
        if ($plan.PSObject.Properties['ServerScripts'] -and $plan.ServerScripts.Contains('LNX01')) { @($plan.ServerScripts['LNX01']) | Where-Object { $_ } | Should -BeNullOrEmpty }
    }

    It 'offers the whole request without the doubt, sent as it is, or nothing done, which is also what passing takes' {
        $plan = New-LambekPlan -Text 'liste les fichiers dans C:\Logs puis supprime peut-être les fichiers .log dedans'
        $hosted = & $module { param($p) ConvertTo-LambekHostPlan -Id 'p' -Plan $p } $plan
        $offers = @($hosted.steps | Where-Object { $_.offers.Count -gt 0 })[0].offers
        $offers.Count | Should -Be 2
        $offers[0].say | Should -BeExactly 'liste les fichiers dans C:\Logs puis supprime les fichiers .log dedans'
        $offers[0].send | Should -BeTrue
        $offers[0].default | Should -BeFalse
        $offers[1].label | Should -BeExactly 'Ne rien faire'
        $offers[1].stop | Should -BeTrue
        $offers[1].reply | Should -BeExactly "D'accord, je ne fais rien."
        $offers[1].default | Should -BeTrue
    }
}

Describe 'A server named alone' {

    It 'asks what to do on "<Text>", with an example that works, in the language of the conversation' -ForEach @(
        @{ Text = 'LNX01'; Hint = 'fr'; Answer = 'Que voulez-vous faire sur LNX01 ? Par exemple : « liste les fichiers sur LNX01 ».' }
        @{ Text = 'sur LNX01'; Hint = 'fr'; Answer = 'Que voulez-vous faire sur LNX01 ? Par exemple : « liste les fichiers sur LNX01 ».' }
        @{ Text = 'WIN01'; Hint = 'en'; Answer = 'What do you want to do on WIN01? For example: "list the files on WIN01".' }
    ) {
        & $module { param($h) $script:LanguageHint = $h } $Hint
        $plan = New-LambekPlan -Text $Text
        $plan | ConvertTo-LambekAnswer -Brief | Should -BeExactly $Answer
        @($plan.Steps | Where-Object Action).Count | Should -Be 0
    }

    It 'gives an example that is itself understood: "<Example>"' -ForEach @(
        @{ Example = 'liste les fichiers sur LNX01' }
        @{ Example = 'list the files on LNX01' }
        @{ Example = 'zeige die Dateien auf LNX01' }
        @{ Example = 'toon de bestanden op LNX01' }
        @{ Example = 'lista los archivos en LNX01' }
        @{ Example = 'elenca i file su LNX01' }
        @{ Example = 'lista os ficheiros em LNX01' }
    ) {
        $plan = New-LambekPlan -Text $Example
        @($plan.Steps | Where-Object Action)[0].Action | Should -Be 'files.list'
        @($plan.Targets.Name) | Should -Be @('LNX01')
    }
}
