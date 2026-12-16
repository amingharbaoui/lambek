function Test-LambekSaidBack {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        # The thing told
        [Parameter(Mandatory)]
        [pscustomobject] $Fact,

        # The sentence Lambek is about to say for it
        [Parameter(Mandatory)]
        [string] $Sentence
    )

    # The round trip: the sentence is read again as a listener would read it, and must give the thing told back.
    # The same verb, the same one who does it, the same complements; a sentence that reads otherwise is not said
    $language = $Fact.Language
    $plain = { param($text) ((ConvertTo-LambekNormalizedText -Text "$text") -replace '[^\p{L}\p{N}\\/:._-]+', ' ').Trim() }
    $general = (Get-LambekLexicon -Language $language).Dialogue['General']
    # "your sister" said back is "my sister" told: whose it is changes side, the rest must not
    # (a word that says whose is one its language learned, or a form of the same lemma, as its forms model or its
    # dictionary reads it: "deine" of "deinen", "tua" of "teu")
    $forms = Get-LambekFormModel -Language $language
    $ownerLemmas = @(if ($forms) {
            foreach ($word in @($general['Owners'])) { $tags = $null; if ($word -and $forms.Tags.TryGetValue("$word", [ref] $tags) -and @($tags).Count -gt 0) { ([string] $forms.LemmaFor("$word", @($tags)[0])).ToLowerInvariant() } }
        })
    $isOwner = {
        param($word)
        if ($word -in @($general['Owners'])) { return $true }
        if (-not $forms -or $ownerLemmas.Count -eq 0) { return $false }
        $entries = $null
        if ($forms.Lexicon -and $forms.Lexicon.TryGet($word, [ref] $entries)) {
            if (@(@($entries) | Where-Object { "$($_.Upos)" -eq 'DET' -and ([string] $_.Lemma).ToLowerInvariant() -in $ownerLemmas }).Count -gt 0) { return $true }
        }
        return $false
    }
    $owner = { param($text) (((& $plain $text) -split ' ') | ForEach-Object { if (& $isOwner $_) { '@' } else { $_ } }) -join ' ' }
    try { $request = ConvertTo-LambekRequest -Text $Sentence -Language $language } catch { return $false }

    if ("$($Fact.Action)".StartsWith('verb:')) {
        $reading = Get-LambekGeneralReading -Request $request -Listener
        # (a word that says whose that the grammar of the language never met, "deine": read with the one told in its
        # place, as whose it is is compared apart)
        if (-not $reading) {
            $told = @([regex]::Matches("$($Fact.Text)", '\p{L}+') | ForEach-Object Value | Where-Object { & $isOwner (& $plain $_) })
            $said = @([regex]::Matches($Sentence, '\p{L}+') | Where-Object { & $isOwner (& $plain $_.Value) })
            if ($told.Count -gt 0 -and $told.Count -eq $said.Count) {
                $swapped = $Sentence
                for ($k = $said.Count - 1; $k -ge 0; $k--) {
                    $with = $told[$k]
                    if ($said[$k].Value -cmatch '^\p{Lu}') { $with = $with.Substring(0, 1).ToUpperInvariant() + $with.Substring(1) } else { $with = $with.ToLowerInvariant() }
                    $swapped = $swapped.Substring(0, $said[$k].Index) + $with + $swapped.Substring($said[$k].Index + $said[$k].Length)
                }
                try { $reading = Get-LambekGeneralReading -Request (ConvertTo-LambekRequest -Text $swapped -Language $language) -Listener } catch { $reading = $null }
            }
        }
        if (-not $reading -or $reading.Kind -ne 'statement') { return $false }
        if ("verb:$(& $plain $reading.Verb)" -ne (& $plain $Fact.Action)) { return $false }
        if ($reading.Agent -ne $Fact.Agent) { return $false }
        if ([bool] ($reading.PSObject.Properties['Negated'] -and $reading.Negated) -ne [bool] ($Fact.PSObject.Properties['Negated'] -and $Fact.Negated)) { return $false }
        if ($Fact.Agent -ne 'speaker' -and (& $owner $reading.Name) -ne (& $owner $Fact.Name)) { return $false }
        if ($Fact.PSObject.Properties['Values']) { $roles = $Fact.Values } else { $roles = $Fact.Parameters }
        if (@($reading.Roles.Keys).Count -ne @($roles.Keys).Count) { return $false }
        # ("my boss calls me" said back is "your boss calls you": the one who speaks, on the other side)
        $me = { param($text, $words) $value = & $owner $text; if ($value -in @($words)) { '@me' } else { $value } }
        foreach ($name in $roles.Keys) {
            if (-not $reading.Roles.Contains($name)) { return $false }
            if ((& $me $reading.Roles[$name] (@($general['Addressee']))) -ne (& $me $roles[$name] (@($general['Me']) + @($general['Speakers'])))) { return $false }
        }
        return $true
    }

    # A thing told about an action of a pack: the sentence must still carry every value, and the verb of the action
    $told = ConvertTo-LambekRequest -Text $(if ($Fact.PSObject.Properties['Said'] -and $Fact.Said) { "$($Fact.Said)" } else { "$($Fact.Text)" }) -Language $language
    if (-not (Test-LambekSameEntity -Before $told -After $request) -or -not (Test-LambekSameEntity -Before $request -After $told)) { return $false }
    $verbs = @((Get-LambekAction -Id $Fact.Action).Action.Verbs)
    return @($request.Words | Where-Object { $_ -in $verbs }).Count -gt 0
}
