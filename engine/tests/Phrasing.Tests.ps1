BeforeAll {
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force
    foreach ($pack in 'files', 'code', 'audit') { Import-LambekPack -Path "$PSScriptRoot/../../dsl/$pack" | Out-Null }
}

# Tournures of bench/phrasings.json that were read wrong, read right
Describe 'An order opened by its verb, in a language that leaves the subject out' {

    It 'reads "<Text>" as an order, never as something the user told of himself' -ForEach @(
        # ("crea" is also "creer" in the subjunctive, "yo crea", which the dictionary gives without saying so)
        @{ Text = 'Crea un directorio'; Action = 'files.create' }
        @{ Text = 'Crie uma pasta'; Action = 'files.create' }
    ) {
        $plan = New-LambekPlan -Text $Text
        @($plan.Steps | ForEach-Object Action) | Should -Contain $Action
    }

    It 'still keeps what the user tells of himself without saying "yo"' {
        New-LambekPlan -Text 'Trabajo en Madrid' | ConvertTo-LambekAnswer | Should -BeLike '*Yo trabajo en Madrid*'
    }
}

Describe 'A message that names files' {

    It 'is never thanked for as a feeling told: "<Text>"' -ForEach @(
        @{ Text = 'Lista solo directorios en el directorio actual' }
    ) {
        $answer = New-LambekPlan -Text $Text | ConvertTo-LambekAnswer
        $answer | Should -Not -BeLike '*Gracias por decírmelo*'
    }
}
