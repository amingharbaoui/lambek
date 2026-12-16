function ConvertTo-LambekCategorySingular {
    param(
        [string] $Text,
        [string] $Language,
        # Whether the words name a kind ("chats"), or say what something is like ("noirs"); not said, the article and
        # the dictionary tell
        [object] $Noun = $null
    )

    # One of a kind said in the plural: "chats noirs de ma soeur" is "un chat noir de ma soeur", "mammals" is
    # "a mammal", "noirs" is "noir". The noun gives its gender, the adjectives agree with it; nothing when the
    # dictionary does not know a word
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $dictionary = Get-LambekDictionary -Language $Language
    if (-not $dictionary) { return $null }
    $words = @($Text.Trim() -split ' ' | Where-Object { $_ })
    $articles = @($data['PluralArticles']) + @($data['Articles'])
    if ($words.Count -gt 1 -and (ConvertTo-LambekNormalizedText -Text $words[0]) -in $articles) { $words = @($words | Select-Object -Skip 1); $Noun = $true }
    $of = -1
    for ($i = 1; $i -lt $words.Count; $i++) { if ((ConvertTo-LambekNormalizedText -Text $words[$i]) -in @($data['Of'])) { $of = $i; break } }
    $head = @($words)
    $rest = ''
    if ($of -gt 0) { $head = @($words[0..($of - 1)]); $rest = ' ' + (@($words | Select-Object -Skip $of) -join ' ') }
    $entries = [System.Collections.Generic.List[object]]::new()
    foreach ($word in $head) { $entries.Add(@($dictionary.Lemmas((ConvertTo-LambekNormalizedText -Text $word), $Language))) }
    # The noun, and its gender: the first word where the language puts the noun first (where it has genders), else the last
    $nounAt = -1
    $gender = 'm'
    $gendered = $data['Indefinite']['f'] -ne $data['Indefinite']['m']
    $place = $(if ($gendered) { 0 } else { $head.Count - 1 })
    $isNoun = @($entries[$place] | Where-Object { $_.Pos -eq 'n' }).Count -gt 0
    $isAdjective = @($entries[$place] | Where-Object { $_.Pos -eq 'a' }).Count -gt 0
    if ($null -eq $Noun) { $Noun = $isNoun -and -not $isAdjective }
    if ($Noun) {
        if (-not $isNoun) { return $null }
        $nounAt = $place
        $found = @($entries[$place] | Where-Object { $_.Pos -eq 'n' -and "$($_.Tag)" -match '^[mf]' } | Select-Object -First 1)
        if ($found.Count -gt 0) { $gender = "$($found[0].Tag)".Substring(0, 1) }
        else {
            # (a noun the dictionary gives no gender: the one the forms model of the language reads it with, when all
            # its readings as a noun agree, "chevres" is feminine)
            $model = Get-LambekFormModel -Language $Language
            $read = @()
            if ($model) {
                $read = @(@($model.Analyze($head[$place])) + @($model.Read([string[]] @($head[$place]))) | Where-Object { "$($_.Upos)" -eq 'NOUN' } |
                        ForEach-Object { if ("|$($_.Feats)|" -match '\|Gender=(Masc|Fem)\|') { $Matches[1] } } | Select-Object -Unique)
            }
            if ($read.Count -eq 1) { $gender = $(if ($read[0] -eq 'Fem') { 'f' } else { 'm' }) }
        }
    }
    $indefinite = $data['Indefinite']
    $said = @(for ($i = 0; $i -lt $head.Count; $i++) {
            $pos = $(if ($i -eq $nounAt) { 'n' } else { 'a' })
            $lemma = @($entries[$i] | Where-Object { $_.Pos -eq $pos } | Select-Object -First 1)
            if ($lemma.Count -eq 0) { return $null }
            $form = $null
            if ($data['VerbForms']['one']) {
                # (a word that does not change with the number has its form for the gender alone: "souris"; one the
                # dictionary gives no gender has its form for one alone: "chevre")
                foreach ($tag in "$($gender)s", $gender, 's') {
                    $forms = @($dictionary.Forms("$($lemma[0].Lemma)", $Language, $pos, $tag))
                    # (the lemma itself when it is one of them, else the form nearest the word written: "travail" for
                    # "travaux", never "taf", another word the dictionary lists for it)
                    if ($forms.Count -gt 1) {
                        $written = "$($head[$i])".ToLowerInvariant()
                        $shared = { param($f) $n = 0; while ($n -lt $f.Length -and $n -lt $written.Length -and [char]::ToLowerInvariant($f[$n]) -eq $written[$n]) { $n++ }; $n }
                        $forms = @(@($forms | Where-Object { "$_" -ceq "$($lemma[0].Lemma)" }) + @($forms | Sort-Object -Stable { -(& $shared "$_") }) | Select-Object -Unique)
                    }
                    if ($forms.Count -gt 0) { $form = "$($forms[0])"; break }
                }
            }
            else { $form = "$($lemma[0].Lemma)" }
            if (-not $form) { return $null }
            $form
        })
    $phrase = ($said -join ' ') + $rest
    if ($nounAt -lt 0) { return $phrase }
    $article = "$($indefinite[$gender])"
    if ($indefinite.Contains('vowel') -and $phrase -match '^[aeiouAEIOU]') { $article = "$($indefinite['vowel'])" }
    return "$article $phrase"
}
