function Resolve-LambekWorldThread {
    # A question about the world that leans on the one answered just before in this chat (LastWorld, kept by the host):
    # "c'est qui Einstein ?" then "il est mort quand ?": the pronoun is one of the things of that answer, the one it
    # named first, when its gender allows it; "la capitale de la Belgique ?" then "et de l'Italie ?": the same question
    # asked of the new name. It is read by the reader of facts, which answers only when every word is read, and the
    # answer names the thing it is about; anything else is left to the other readers
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text
    )

    $last = $script:LastWorld
    if (-not $last -or $Text.Length -gt 120) { return $null }
    $base = Get-LambekFactBase
    if (-not $base) { return $null }
    $plain = [LambekFacts]::Plain($Text)
    $words = @($plain -split ' ' | Where-Object { $_ })
    if ($words.Count -eq 0) { return $null }
    $language = Get-LambekLanguage -Tokens @(Get-LambekLanguageToken -Text $Text)
    $languages = @(@($language) + @($last.Language) + @(Get-LambekAvailableLanguage) | Select-Object -Unique | Where-Object { (Get-LambekLexicon -Language $_).Facts })
    $things = @($last.Ids | ForEach-Object { $base.Thing($_) } | Where-Object { $_ })
    if ($things.Count -eq 0) { return $null }

    # A pronoun for someone or something else than the two who speak
    $model = Get-LambekFormModel -Language $language
    # (joined to its verb by a hyphen, "avait-il", it is read apart)
    $apart = $Text -replace '(?<=\p{L})-(?:\p{L}-)?(?=\p{L}+(?:\W|$))', ' '
    $pronouns = @(if ($model) { $model.ReadText($apart) | Where-Object { "$($_.Upos)" -eq 'PRON' -and "|$($_.Feats)|" -match '\|Person=3\|' -and "|$($_.Feats)|" -match '\|PronType=Prs\|' -and "|$($_.Feats)|" -notmatch '\|(?:Poss|Reflex)=Yes\|' } })
    if ($pronouns.Count -eq 1) {
        $said = [LambekFacts]::Plain("$($pronouns[0].Form)")
        $at = [array]::IndexOf($words, $said)
        $feats = "|$($pronouns[0].Feats)|"
        if ($said -and $at -ge 0 -and $feats -notmatch '\|Number=Plur\|' -and @($words | Where-Object { $_ -ceq $said }).Count -eq 1) {
            foreach ($thing in $things) {
                $female = @($thing.Values('P21') | Where-Object { $_.Value -in 'Q6581072', 'Q1052281' }).Count -gt 0
                if ($thing.Is('person')) {
                    if (($female -and $feats -match '\|Gender=Masc\|') -or (-not $female -and $feats -match '\|Gender=Fem\|') -or $feats -match '\|Gender=Neut\|') { continue }
                }
                $name = [LambekFacts]::Plain($thing.Label($language))
                if (-not $name) { continue }
                # ("quel age a-t-il ?": the t that only joins the pronoun to its verb goes with it)
                $before = @(if ($at -gt 0) { $words[0..($at - 1)] })
                if ($before.Count -gt 1 -and $before[-1].Length -eq 1 -and $Text -match "-\p{L}-$([regex]::Escape("$($pronouns[0].Form)"))") { $before = @($before[0..($before.Count - 2)]) }
                $after = @(if ($at + 1 -lt $words.Count) { $words[($at + 1)..($words.Count - 1)] })
                $whole = (@($before) + @($name) + @($after)) -join ' '
                $read = Resolve-LambekFactReading -Plain $whole -Asked $true -Languages $languages -PinName $name -Pin $thing -Text $whole
                if ($read -and $read.Fact) { return [pscustomobject]@{ Language = $read.Language; Reply = $read.Reply; Text = $whole } }
            }
        }
        return $null
    }

    # "et de l'Italie ?": a name, the small words around it, and nothing else
    if ($words.Count -gt 6) { return $null }
    $mentions = @($base.Find($plain) | Where-Object { -not ($_.PSObject.Properties['Given'] -and $_.Given) } | Sort-Object Length -Descending)
    if ($mentions.Count -eq 0) { return $null }
    $new = $mentions[0]
    $small = (Get-LambekLexicon -Language $language).StopWords
    $left = @(for ($i = 0; $i -lt $words.Count; $i++) { if (($i -lt $new.Start -or $i -ge $new.Start + $new.Length) -and $words[$i].Length -gt 1 -and -not $small.Contains($words[$i])) { $words[$i] } })
    # (it opens with a word that goes on, or is asked with a question mark)
    $goesOn = $new.Start -gt 0 -and $small.Contains($words[0])
    if ($left.Count -gt 0 -or -not ($goesOn -or $Text.TrimEnd().EndsWith('?'))) { return $null }
    $question = " $([LambekFacts]::Plain($last.Text)) "
    foreach ($thing in $things) {
        $name = @($base.Find($question.Trim()) | Where-Object { @($_.Things | ForEach-Object { $_.Id }) -contains $thing.Id } | Sort-Object Length -Descending | Select-Object -First 1)
        if ($name.Count -eq 0 -or $name[0].Name -ceq $new.Name) { continue }
        $whole = $question.Replace(" $($name[0].Name) ", " $($new.Name) ").Trim()
        $read = Resolve-LambekFactReading -Plain $whole -Asked $true -Languages $languages -Text $whole
        if ($read -and $read.Fact) { return [pscustomobject]@{ Language = $read.Language; Reply = $read.Reply; Text = $whole } }
    }
    return $null
}
