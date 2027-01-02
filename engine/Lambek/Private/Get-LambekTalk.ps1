function Get-LambekTalk {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text,

        [Parameter(Mandatory)]
        [string] $Language,

        # What Lambek can help with, and one example request
        [string] $Topics = '',

        [string] $Example = '',

        # Pick among the phrasings (only when the answer is said, once per message)
        [switch] $Vary
    )

    $lexicon = Get-LambekLexicon -Language $Language
    if ($lexicon.Talk.Count -eq 0) { return $null }

    # Plain words, without accents or punctuation
    $normalized = (ConvertTo-LambekNormalizedText -Text $Text) -replace '[^\p{L}\p{N}\s]', ' '
    $words = @($normalized -split '\s+' | Where-Object { $_ })
    if ($words.Count -eq 0) { return $null }
    # The shorthand of chats is read in full ("slt", "cmt tu vas")
    if ($lexicon.Shorthand) {
        $words = @(foreach ($word in $words) {
                if ($lexicon.Shorthand.Contains($word)) { @(((ConvertTo-LambekNormalizedText -Text "$($lexicon.Shorthand[$word])") -replace '[^\p{L}\p{N}\s]', ' ') -split '\s+' | Where-Object { $_ }) }
                else { $word }
            })
    }

    # Phrases found in the message; the first kind in the file wins
    $covered = [bool[]]::new($words.Count)
    $found = [System.Collections.Generic.List[string]]::new()
    foreach ($name in $lexicon.Talk.Keys) {
        foreach ($phrase in $lexicon.Talk[$name].Phrases) {
            for ($start = 0; $start -le $words.Count - $phrase.Count; $start++) {
                $same = $true
                for ($i = 0; $i -lt $phrase.Count; $i++) {
                    # (the same word, or a word too far apart to be a typo, is told at once, without a call)
                    $word = $words[$start + $i]
                    $expected = $phrase[$i]
                    if ($word -eq $expected) { continue }
                    if ($expected.Length -lt 5 -or [math]::Abs($word.Length - $expected.Length) -gt 1 -or -not (Test-LambekTalkWord -Word $word -Expected $expected)) { $same = $false; break }
                }
                if (-not $same) { continue }
                for ($i = 0; $i -lt $phrase.Count; $i++) { $covered[$start + $i] = $true }
                if (-not $found.Contains($name)) { $found.Add($name) }
            }
        }
    }
    if ($found.Count -eq 0) { return $null }

    # Small talk only: at most one other meaningful word
    $other = 0
    for ($i = 0; $i -lt $words.Count; $i++) {
        if ($covered[$i] -or $words[$i] -eq 'lambek' -or $lexicon.StopWords.Contains($words[$i])) { continue }
        $other++
    }
    if ($other -gt 1) { return $null }
    # (a refusal, a laugh or a reproach is one only when nothing else is said: "non, Downloads" says more than no, and
    # "no, vale" agrees)
    $alone = @($found | Where-Object { $_ -in 'Cancel', 'Laugh', 'Unhappy' })
    if ($alone.Count -gt 0 -and ($other -gt 0 -or @($found | Where-Object { $_ -notin 'Cancel', 'Laugh', 'Unhappy', 'Thanks' }).Count -gt 0)) {
        foreach ($name in $alone) { [void] $found.Remove($name) }
        if ($found.Count -eq 0) { return $null }
    }
    # Nor an agreement said with the "not" of the language: "pas cool", "non va bene" agree with nothing ("no, vale" does)
    if ($found[0] -eq 'Okay' -and $lexicon.Dialogue -and $lexicon.Dialogue['General']) {
        foreach ($denial in @(@($lexicon.Dialogue['General']['Negations']) + @($lexicon.Dialogue['General']['Not']) | Where-Object { $_ } | Select-Object -Unique)) {
            $plainDenial = ConvertTo-LambekNormalizedText -Text "$denial"
            $at = [array]::IndexOf($words, $plainDenial)
            if ($at -ge 0 -and -not $covered[$at] -and (ConvertTo-LambekNormalizedText -Text $Text) -notmatch "(^|[^\p{L}])$([regex]::Escape($plainDenial))\s*[,;.!]") { return $null }
        }
    }
    # Nor "how are you" said of something named after it by an adposition: the question asks after that thing, not
    # after Lambek ("quoi de neuf sur le climat", "how is it going with the move")
    if ($found[0] -in 'HowAreYou', 'News' -and $other -gt 0) {
        $forms = Get-LambekFormModel -Language $Language
        for ($i = 0; $forms -and $i -lt $words.Count; $i++) {
            if ($covered[$i]) { continue }
            $tags = $null
            if (-not $forms.Tags.TryGetValue($words[$i], [ref] $tags) -or @($tags | Where-Object { "$_" -match '^ADP\|' }).Count -eq 0) { continue }
            for ($j = $i + 1; $j -lt $words.Count; $j++) {
                if (-not $covered[$j] -and $words[$j] -ne 'lambek' -and -not $lexicon.StopWords.Contains($words[$j])) { return $null }
            }
        }
    }
    # Nor a sentence that counts with the words of small talk: a number written in figures ("Tengo 3 gracias": counted
    # things, not thanks), or the words the language asks how many with ("Quante grazie ho?")
    if ($Text -match '\d') { return $null }
    if ($lexicon.Dialogue -and $lexicon.Dialogue['General']) {
        $line = " $($words -join ' ') "
        foreach ($phrase in @($lexicon.Dialogue['General']['HowMany'] | Where-Object { $_ })) {
            $plainPhrase = ((ConvertTo-LambekNormalizedText -Text "$phrase") -replace '[^\p{L}\p{N}\s]', ' ' -replace '\s+', ' ').Trim()
            if ($plainPhrase -and $line.Contains(" $plainPhrase ")) { return $null }
        }
    }

    # Some answers depend on the chat: incognito or saved
    $talk = $lexicon.Talk[$found[0]]
    if ($talk.ReplyOff -and -not $script:Incognito) { return $talk.ReplyOff }
    $reply = @($talk.Reply)[0]
    if ($Vary) { $reply = Select-LambekVariant -Key "$Language|talk|$($found[0])" -Variants @($talk.Reply) }
    return $reply -f $Topics, $Example
}
