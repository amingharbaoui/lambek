BeforeAll {
    $env:LAMBEK_DATA = Join-Path $TestDrive 'data'
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force
    Import-LambekPack -Path "$PSScriptRoot/../../dsl/files" | Out-Null

    function Say {
        param([string] $Text, [string] $Chat, [string] $Language)
        $line = @{ id = 1; method = 'ask'; params = @{ text = $Text; chat = $Chat; language = $Language } } | ConvertTo-Json -Compress
        $json = InModuleScope Lambek -Parameters @{ Line = $line; Audit = (Join-Path $TestDrive 'audit.jsonl') } { param($Line, $Audit) Invoke-LambekHostRequest -Line $Line -AuditPath $Audit }
        return "$(($json | ConvertFrom-Json -AsHashtable).result.answer)"
    }

    # Every string Lambek holds in its memory, as far as it goes from its own variables, and every file it wrote
    function Get-Held {
        $out = [System.Text.StringBuilder]::new()
        $seen = [System.Collections.Generic.HashSet[object]]::new([System.Collections.Generic.ReferenceEqualityComparer]::Instance)
        $walk = $null
        $walk = {
            param($Object, [int] $Depth)
            if ($null -eq $Object -or $Depth -gt 9) { return }
            if ($Object -is [string]) { [void] $out.AppendLine($Object); return }
            if ($Object -is [ValueType]) { return }
            if (-not $seen.Add($Object)) { return }
            if ($Object -is [System.Collections.IDictionary]) { foreach ($key in @($Object.Keys)) { & $walk $key ($Depth + 1); & $walk $Object[$key] ($Depth + 1) }; return }
            if ($Object -is [System.Collections.IEnumerable]) { $count = 0; foreach ($item in $Object) { if (++$count -gt 100000) { break }; & $walk $item ($Depth + 1) }; return }
            if ($Object -is [System.Management.Automation.PSCustomObject]) { foreach ($property in $Object.PSObject.Properties) { & $walk $property.Value ($Depth + 1) }; return }
            $type = $Object.GetType()
            if ($type.Namespace -and $type.Namespace.StartsWith('System')) { return }
            foreach ($property in $type.GetProperties()) { if ($property.GetIndexParameters().Count -gt 0) { continue }; try { & $walk ($property.GetValue($Object)) ($Depth + 1) } catch { $null = $_ } }
            foreach ($field in $type.GetFields()) { try { & $walk ($field.GetValue($Object)) ($Depth + 1) } catch { $null = $_ } }
        }
        # (what was read of the languages, the dictionaries and the world holds no word of the user's)
        $large = '^(Packs|LexiconCache|Dictionaries|FormModels|FactBase|Router|Fluency|WordCounts|Fusion|ActionIndexCache|DomainSenseCache|RoundTripCache|SmallWords|SystemVocabulary|CategoryCircles|LearnedAntonyms|KnowledgeRules|Mcp|PlainForms|DialogueWords|Alphabets|WrittenWords|LearnedSmallWords|NumberWords|KnownExtensions|EntityRules|KeyNeighbors|CategoryEmbeddingWords|NounKinds|TimeWords|CategoryWords|LogicWords|ConditionWords|ToldQuestionWords|CourtesyPatterns|FactGenders|GuardWords|ScoringCache)$'
        foreach ($variable in (InModuleScope Lambek { Get-Variable -Scope Script })) {
            if ($variable.Name -match $large) { continue }
            & $walk $variable.Value 0
        }
        foreach ($file in Get-ChildItem -LiteralPath $env:LAMBEK_DATA -Recurse -File -ErrorAction SilentlyContinue) {
            if ($file.Extension -in '.dll', '.pdb') { continue }
            [void] $out.AppendLine((Get-Content -LiteralPath $file.FullName -Raw -ErrorAction SilentlyContinue))
        }
        return $out.ToString()
    }
}

AfterAll {
    InModuleScope Lambek { Clear-LambekTold; $script:Told = $null }
}

Describe 'The canary: a name never seen, told, used, forgotten, then looked for everywhere' {

    BeforeEach {
        InModuleScope Lambek { Clear-LambekTold; $script:Told = $null; $script:HostState = @{ Plans = [ordered]@{}; Simulations = @{}; Approvals = @{} } }
    }

    It 'leaves no trace of <Name> in <Language>, in its answers, its memory or its files' -ForEach @(
        @{ Language = 'fr'; Name = 'Quiltrix'; Told = 'Quiltrix est un chien.', 'Tous les chiens aboient.'; Asked = 'Quiltrix aboie-t-il ?'; Yes = 'Oui*'; Forget = 'Oublie que Quiltrix est un chien.' }
        @{ Language = 'en'; Name = 'Vornakel'; Told = 'Vornakel is a dog.', 'All dogs bark.'; Asked = 'Does Vornakel bark?'; Yes = 'Yes*'; Forget = 'Forget that Vornakel is a dog.' }
        @{ Language = 'de'; Name = 'Zebrosch'; Told = 'Zebrosch ist ein Hund.', 'Alle Hunde bellen.'; Asked = 'Bellt Zebrosch?'; Yes = 'Ja*'; Forget = 'Vergiss, dass Zebrosch ein Hund ist.' }
        @{ Language = 'es'; Name = 'Mirdavel'; Told = 'Mirdavel es un perro.', 'Todos los perros ladran.'; Asked = '¿Ladra Mirdavel?'; Yes = 'Sí*'; Forget = 'Olvida que Mirdavel es un perro.' }
        @{ Language = 'it'; Name = 'Tolbrene'; Told = 'Tolbrene è un cane.', 'Tutti i cani abbaiano.'; Asked = 'Tolbrene abbaia?'; Yes = 'Sì*'; Forget = 'Dimentica che Tolbrene è un cane.' }
        @{ Language = 'pt'; Name = 'Varquino'; Told = 'Varquino é um cão.', 'Todos os cães ladram.'; Asked = 'Varquino ladra?'; Yes = 'Sim*'; Forget = 'Esquece que Varquino é um cão.' }
        @{ Language = 'nl'; Name = 'Sneldrik'; Told = 'Sneldrik is een hond.', 'Alle honden blaffen.'; Asked = 'Blaft Sneldrik?'; Yes = 'Ja*'; Forget = 'Vergeet dat Sneldrik een hond is.' }
        @{ Language = 'fr'; Name = 'Zorbanek'; Told = 'Rex est plus grand que Zorbanek.', 'Zorbanek est plus grand que Max.'; Asked = 'Rex est-il plus grand que Max ?'; Yes = 'Oui*'; Forget = 'Oublie que Zorbanek est plus grand que Max.', 'Oublie que Rex est plus grand que Zorbanek.' }
        @{ Language = 'en'; Name = 'Plundrel'; Told = 'Rex is taller than Plundrel.', 'Plundrel is taller than Tom.'; Asked = 'Is Rex taller than Tom?'; Yes = 'Yes*'; Forget = 'Forget that Plundrel is taller than Tom.', 'Forget that Rex is taller than Plundrel.' }
        @{ Language = 'de'; Name = 'Krastovin'; Told = 'Rex ist größer als Krastovin.', 'Krastovin ist größer als Tom.'; Asked = 'Ist Rex größer als Tom?'; Yes = 'Ja*'; Forget = 'Vergiss, dass Krastovin größer als Tom ist.', 'Vergiss, dass Rex größer als Krastovin ist.' }
        @{ Language = 'fr'; Name = 'Plimsor'; Told = 'Plimsor croit que Rex est un chien.', 'Plimsor croit que tous les chiens aboient.'; Asked = 'Plimsor croit-il que Rex aboie ?'; Yes = 'Oui*'; Forget = 'Oublie que Plimsor croit que Rex est un chien.', 'Oublie que Plimsor croit que tous les chiens aboient.' }
        @{ Language = 'es'; Name = 'Garvetta'; Told = 'Garvetta cree que Rex es un perro.', 'Garvetta cree que todos los perros ladran.'; Asked = '¿Cree Garvetta que Rex ladra?'; Yes = 'Sí*'; Forget = 'Olvida que Garvetta cree que Rex es un perro.', 'Olvida que Garvetta cree que todos los perros ladran.' }
    ) {
        foreach ($line in $Told) { $null = Say $line 'told' $Language }
        Say $Asked 'told' $Language | Should -BeLike $Yes
        Get-Held | Should -Match $Name
        foreach ($line in @($Forget)) { $null = Say $line 'told' $Language }
        Get-Held | Should -Not -Match $Name
        Say $Asked 'told' $Language | Should -Not -BeLike $Yes
        Say $Asked 'another' $Language | Should -Not -BeLike $Yes
    }

    It 'forgets in every chat what one chat forgets' {
        $null = Say 'Brimvol est un chien.' 'one' 'fr'
        Say 'Brimvol est-il un chien ?' 'one' 'fr' | Should -BeLike 'Oui*'
        $null = Say 'Oublie que Brimvol est un chien.' 'two' 'fr'
        Get-Held | Should -Not -Match 'Brimvol'
        Say 'Brimvol est-il un chien ?' 'one' 'fr' | Should -Not -BeLike 'Oui*'
    }

    It 'leaves nothing once everything is forgotten' {
        $null = Say 'Trelmaso is a cat.' 'one' 'en'
        $null = Say 'Forget everything I told you.' 'two' 'en'
        Get-Held | Should -Not -Match 'Trelmaso'
        Say 'Is Trelmaso a cat?' 'one' 'en' | Should -Not -BeLike 'Yes*'
    }

    It 'reads a rule told in one language after one told in another' {
        $null = Say 'Tous les chiens aboient.' 'one' 'fr'
        Say 'All dogs bark.' 'two' 'en' | Should -BeLike 'Noted*'
    }
}
