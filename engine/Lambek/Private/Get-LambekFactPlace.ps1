function Get-LambekFactPlace {
    # A name as a sentence of the language needs it: in French with its article ("la France"), after "de" ("de la
    # France", "du Japon", "d'Israel") and after "a" ("en France", "au Japon", "aux Etats-Unis", "a Cuba"): taken from
    # the words the user said before it when there are some ("du Nigeria"), else from the gender the treebanks give it
    # (Facts.Places). Nothing when neither tells: the sentence is then said without them. In English, the name, with
    # "the" when the user said it
    param([string] $Label, [string] $Language, [hashtable] $Facts, [string[]] $Before = @(), [object] $Thing)

    $last = "$(@($Before | Select-Object -Last 1))"
    $places = $(if ($Facts.Contains('Places')) { $Facts['Places'] })
    if (-not $places) {
        $the = $(if ($last -eq 'the') { "the $Label" } else { $Label })
        return [pscustomobject]@{ The = $the; Of = $the; In = $the }
    }
    # A city takes no article ("de Paris", "de Lyon") but the one of its own name, joined to the small word before it
    # when the two make one word ("Le Havre": "du Havre") and kept with the name when they do not ("de La Rochelle")
    $city = $Thing -and $Thing.Is('city')
    if ($city -and $Label.Contains(' ')) {
        $own, $rest = $Label -split ' ', 2
        $own = [LambekFacts]::Plain($own)
        if ($places['Before'].Contains($own) -and $own -eq [LambekFacts]::Plain((@($places['Forms']["$($places['Before'][$own])"])[0] -f ''))) {
            $forms = @($places['Forms']["$($places['Before'][$own])"])
            if (@([LambekFacts]::Plain(($forms[1] -f '')) -split ' ') -ccontains $own) { $rest = $Label; $forms = @($places['Forms']['none']) }
            return [pscustomobject]@{ The = $Label; Of = $forms[1] -f $rest; In = $forms[2] -f $rest }
        }
    }
    $vowel = [LambekFacts]::Plain($Label) -match '^[aeiouy]'
    $two = (@($Before | Select-Object -Last 2) -join ' ')
    $article = $null
    if ($two -and $places['Before'].Contains($two)) { $article = "$($places['Before'][$two])" }
    elseif ($last -and $places['Before'].Contains($last)) { $article = "$($places['Before'][$last])" }
    # Said without an article, or with "en" that does not tell the gender: the gender the treebanks give
    if ($article -in $null, 'none', 'en') {
        $gender = $(if (-not $city) { Get-LambekFactGender -Word (($Label -split '[ -]')[0]) -Language $Language -Facts $Facts })
        if ($gender -eq 'Plur') { $article = 'les' }
        elseif ($vowel -and ($gender -or $article -eq 'en')) { $article = 'l' }
        elseif ($gender -eq 'Masc') { $article = 'le' }
        elseif ($gender -eq 'Fem') { $article = 'la' }
        elseif ($article -eq 'en') { $article = $(if ($vowel) { 'l' } else { 'la' }) }
        elseif ($article -eq 'none') { $article = $(if ($vowel) { 'none-vowel' } else { 'none' }) }
    }
    # (before a vowel, the article loses its own: "de l'Italie", whatever was said before the name this one replaces)
    if ($article -in 'le', 'la' -and [LambekFacts]::Plain($Label) -match '^[aeiou]') { $article = 'l' }
    if (-not $article -or -not $places['Forms'].Contains($article)) { return $null }
    $forms = @($places['Forms'][$article])
    return [pscustomobject]@{ The = $forms[0] -f $Label; Of = $forms[1] -f $Label; In = $forms[2] -f $Label }
}
