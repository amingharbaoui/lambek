function Get-LambekApposedName {
    # "un dossier vacances", "le fichier budget", "een map werk": the name said right after the noun of a file or a
    # folder, with no word to bring it in. One file or one folder is meant (the noun is singular), and the word is none
    # the languages say about a thing: no small word, no adjective ("un dossier vide"), no kind of file ("un fichier
    # texte"), nothing the pack itself reads. In "dans le dossier cours", the folder is a place: it is looked for by its
    # name in the folders the user gave, and is a path when there is exactly one
    [CmdletBinding()]
    param(
        # The text, where the names already read are marks (Get-LambekEntity)
        [Parameter(Mandatory)]
        [string] $Text,

        [Parameter(Mandatory)]
        [string] $Language,

        # The names already read, by the number of their mark
        [AllowEmptyCollection()]
        [object[]] $Entities = @()
    )

    $nouns = Get-LambekNamingNoun -Language $Language
    if ($nouns.Count -eq 0) { return }
    $places = Get-LambekPlaceWord -Language $Language
    $creates = @($script:Packs.Values | ForEach-Object { $_.Actions } | Where-Object { @($_.Parameters | Where-Object { $_['Names'] }).Count -gt 0 } | ForEach-Object { $_.Verbs })
    $lexicon = Get-LambekLexicon -Language $Language
    $dictionary = Get-LambekDictionary -Language $Language

    # ("the src folder", "de cours map": a language may put the name of a folder before its noun)
    $after = @([regex]::Matches($Text, "(?<![\p{L}\p{N}_])(?<noun>\p{L}+)(?=\s+(?:(?<v>[\p{L}\p{N}][\p{L}\p{N}_-]*)(?![\w\\/:]|\.\w)|`u{1}(?<mark>.)`u{1}))"))
    $ahead = @([regex]::Matches($Text, '(?<![\p{L}\p{N}_\\/:.-])(?<v>[\p{L}\p{N}][\p{L}\p{N}_-]*)(?=\s+(?<noun>\p{L}+)(?=\s*(?:$|[.,;:!?)])))') | Where-Object { $nouns[(ConvertTo-LambekNormalizedText -Text $_.Groups['noun'].Value)] -eq 'Directory' })
    foreach ($match in $after + $ahead) {
        $noun = ConvertTo-LambekNormalizedText -Text $match.Groups['noun'].Value
        if (-not $nouns.ContainsKey($noun)) { continue }
        $leads = $match.Groups['v'].Success -and $match.Groups['v'].Index -eq $match.Index

        # The word before the noun, past its article: a place word makes the folder a place
        $before = @([regex]::Matches($Text.Substring(0, $match.Index), '[\p{L}]+') | ForEach-Object { ConvertTo-LambekNormalizedText -Text $_.Value })
        $placed = $nouns[$noun] -eq 'Directory' -and @($before | Select-Object -Last 2 | Where-Object { $_ -in $places }).Count -gt 0
        # ("les fichiers du dossier cours", "renomme le dossier cours": only an order to create names a folder that is not
        # there yet; in any other, the folder is one that is, looked for by its name)
        if (-not $placed -and $nouns[$noun] -eq 'Directory' -and $before.Count -gt 0) {
            $placed = @(ConvertTo-LambekBaseForm -Tokens $before -Language $Language | Where-Object { $_ -in $creates }).Count -eq 0
        }

        if ($leads -and -not $placed) { continue }

        if ($match.Groups['mark'].Success) {
            # (between quotes: a name, unless it is a path)
            $known = $Entities[[int] [char] $match.Groups['mark'].Value - 0xE000]
            if ($placed -or $known.Type -ne 'quoted' -or "$($known.Value)" -match '[\\/:*?"<>|]') { continue }
            $value = "$($known.Value)"
            $at = $match.Groups['mark'].Index - 1
            $length = 3
        }
        else {
            $value = $match.Groups['v'].Value
            $at = $match.Groups['v'].Index
            $length = $value.Length
            $word = ConvertTo-LambekNormalizedText -Text $value
            if ($lexicon.StopWords.Contains($word) -or (Get-LambekLearnedSmallWord -Language $Language).Contains($word)) { continue }
            # (a word of a pack that names files says what they are, or what to do with them)
            # (but a folder to create may bear the name of a kind of file: "un dossier photos")
            $fresh = $nouns[$noun] -eq 'Directory' -and -not $placed -and -not $nouns.ContainsKey($word) -and (Test-LambekPackThing -Word $word -Language $Language)
            if (-not $fresh -and @($script:Packs.Values | Where-Object { $_.Words.ContainsKey($Language) -and $_.Words[$Language].ContainsKey($noun) -and ($_.Words[$Language].ContainsKey($word) -or ($_.BaseForms.ContainsKey($Language) -and $_.BaseForms[$Language].ContainsKey($word))) }).Count -gt 0) { continue }
            if ((Test-LambekKnownExtension -Extension ".$word") -and -not (Test-LambekLanguageWord -Word $word)) { continue }
            $written = $value -cmatch '\p{Lu}'
            if (-not $written -and $dictionary) {
                # (with its accents: "notes" is not the participle of "noter")
                $read = @($dictionary.Lemmas($value.ToLowerInvariant(), $Language))
                if (@($read | Where-Object { $_.Pos -eq 'n' }).Count -eq 0 -and $read.Count -gt 0) { continue }
                # (an adjective by its own form: "notes" is not that participle, which a dictionary read without accents gives too)
                if (@($read | Where-Object { $_.Pos -notin 'n', 'v', 'a' -or ($_.Pos -eq 'a' -and (ConvertTo-LambekNormalizedText -Text "$($_.Lemma)") -eq $word) }).Count -gt 0) { continue }
            }
        }

        $type = 'called'
        if ($placed) {
            $found = @(Find-LambekNamed -Name $value -Folder)
            if ($found.Count -ne 1) { continue }
            $type = 'path'
            $value = $found[0]
            # (the noun goes with it: "dans le dossier cours" is "dans le ...", as for a path written in full)
            $at = $match.Index
            $length = [math]::Max($match.Groups['v'].Index + $match.Groups['v'].Length, $match.Groups['noun'].Index + $match.Groups['noun'].Length) - $at
        }
        elseif ([IO.Path]::HasExtension($value)) { $type = 'filename' }
        [pscustomobject]@{ Type = $type; Index = $at; Length = $length; Value = $value; Raw = $Text.Substring($at, $length) }
    }
}
