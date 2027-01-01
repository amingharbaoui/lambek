BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../Lambek/Lambek.psd1') -Force
    $script:Data = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../Lambek/Data'))
}

Describe 'The files of the first message, read in the background' {
    It 'gives the same model of a language as reading it directly' {
        $folder = Join-Path $script:Data 'Forms'
        $forms = Join-Path $folder 'it.forms.gz'
        $lexicon = Join-Path $folder 'it.lexicon.gz'
        $learned = Join-Path $folder 'it.learned.gz'
        $direct = [LambekForms]::Load($forms)
        if (Test-Path -LiteralPath $learned) { $direct.AddLearned([LambekSelfReader]::Load($learned)) }
        if (Test-Path -LiteralPath $lexicon) { $direct.Lexicon = [LambekLexicon]::Load($lexicon) }
        [LambekLoading]::Begin('', $folder, @('it'))
        $begun = [LambekLoading]::Forms($forms, $learned, $lexicon)
        $begun.Tags.Count | Should -Be $direct.Tags.Count
        $begun.Tagger.WeightCount | Should -Be $direct.Tagger.WeightCount
        foreach ($sentence in 'il gatto dorme sul divano', 'cancella i file di ieri') {
            $said = { param($model) @($model.ReadText($sentence) | ForEach-Object { "$($_.Form)/$($_.Upos)/$($_.Feats)" }) -join ' ' }
            & $said $begun | Should -Be (& $said $direct)
        }
    }

    It 'gives how often words were written as reading it directly, and only once' {
        $folder = Join-Path $script:Data 'Forms'
        $forms = Join-Path $folder 'it.forms.gz'
        $lexicon = Join-Path $folder 'it.lexicon.gz'
        [LambekLoading]::Begin('', $folder, @('it'))
        $begun = [LambekLoading]::Written($forms, $lexicon)
        $direct = [LambekWritten]::Load($forms, $lexicon)
        $begun.Counts.Total | Should -Be $direct.Counts.Total
        $begun.Counts.Count('gatto') | Should -Be $direct.Counts.Count('gatto')
        $begun.Lexicon.SetEquals($direct.Lexicon) | Should -BeTrue
        # (taken once: asked again, it is read again)
        [object]::ReferenceEquals($begun, [LambekLoading]::Written($forms, $lexicon)) | Should -BeFalse
    }

    It 'reads nothing for a language without a model' {
        { [LambekLoading]::Begin('', (Join-Path $script:Data 'Forms'), @('xx')) } | Should -Not -Throw
    }
}

Describe 'A text as words are compared' {
    It 'reads <Text> as <Plain>' -ForEach @(
        @{ Text = 'Supprime'; Plain = 'supprime' }
        @{ Text = "l'$([char] 0xE9)t$([char] 0xE9)"; Plain = 'l ete' }
        @{ Text = "d$([char] 0xE9)place-les   vite "; Plain = 'deplace les vite' }
        @{ Text = "Stra$([char] 0xDF)e"; Plain = 'strasse' }
        @{ Text = 'app-1.log'; Plain = 'app-1.log' }
        @{ Text = ''; Plain = '' }
    ) {
        InModuleScope Lambek -Parameters @{ Text = $Text } { param($Text) ConvertTo-LambekNormalizedText -Text $Text } | Should -BeExactly $Plain
    }
}
