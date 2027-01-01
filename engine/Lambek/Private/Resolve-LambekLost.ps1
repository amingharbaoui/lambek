function Resolve-LambekLost {
    # "je sais pas", "I don't know", "pas compris", "ich verstehe nicht": the user is lost. That tells nothing of the
    # world: it is never kept as a thing told, and Lambek says how to go on. A message that says what is not known, or who
    # does not know it ("je ne sais pas ou est Rex", "my sister does not know"), is left to the readers.
    # Nothing is written for a language: the verbs that know are those the category reader learned, those that understand
    # are the ones the language agrees with ("compris", "verstanden", "capito"), and its model reads the rest
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text
    )

    # (a few words, and no question)
    $count = [regex]::Matches($Text, '[^\W_]+').Count
    if ($count -lt 2 -or $count -gt 7 -or $Text -match '[?\uFF1F\d]') { return $null }
    $words = @([regex]::Matches($Text, '[^\W_]+') | ForEach-Object { ConvertTo-LambekNormalizedText -Text $_.Value })
    $language = (ConvertTo-LambekRequest -Text $Text).Language
    # (two or three short words pass for another language: one whose "not" the message writes, and whose model knows each of its
    # words, is tried too)
    foreach ($name in @(@($language) + @(Get-LambekAvailableLanguage | Where-Object { $_ -ne $language }))) {
        $lexicon = Get-LambekLexicon -Language $name
        if (-not $lexicon.Dialogue -or -not $lexicon.Dialogue['General'] -or -not $lexicon.Answer['Lost']) { continue }
        $denials = @(@($lexicon.Dialogue['General']['Negations']) + @($lexicon.Dialogue['General']['Not']) | Where-Object { $_ } | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$_" })
        if (@($words | Where-Object { $_ -in $denials }).Count -eq 0) { continue }
        $model = Get-LambekFormModel -Language $name
        if (-not $model) { continue }
        if ($name -ne $language -and @([regex]::Matches($Text.ToLowerInvariant(), '[^\W_]+') | Where-Object { -not $model.Tags.ContainsKey($_.Value) }).Count -gt 0) { continue }
        $knowing = (Get-LambekCategoryEmbeddingWord -Language $name).Knowing
        $grasping = Get-LambekGraspingVerb -Language $name
        $denied = $false; $verb = $null; $speaker = $false; $pointed = $false; $other = $false
        foreach ($word in @($model.ReadText($Text))) {
            $upos = "$($word.Upos)"
            $feats = "|$($word.Feats)|"
            $plain = (ConvertTo-LambekNormalizedText -Text "$($word.Form)").Trim(" '")
            $lemma = ConvertTo-LambekNormalizedText -Text "$($word.Lemma)"
            if ($upos -eq 'PUNCT' -or -not $plain) { continue }
            if ($plain -in $denials -or $feats -like '*|Polarity=Neg|*') { $denied = $true; continue }
            if ($knowing.Contains($lemma) -or $grasping.Contains($lemma)) {
                # ("je ne le comprends pas" may be said of someone)
                if ($verb -or $feats -match '\|Person=[23]\|' -or ($pointed -and -not $knowing.Contains($lemma))) { $other = $true; break }
                $verb = $lemma
                if ($feats -like '*|Person=1|*') { $speaker = $true }
                continue
            }
            if ($upos -eq 'INTJ') { continue }
            if ($upos -eq 'AUX' -and $feats -notmatch '\|Person=[23]\|') { if ($feats -like '*|Person=1|*') { $speaker = $true }; continue }
            if ($upos -eq 'PRON' -and $feats -like '*|Person=1|*' -and $feats -notlike '*|Case=Acc|*') { $speaker = $true; continue }
            if ($upos -eq 'PRON' -and $verb -and $feats -like '*|PronType=Dem|*') { continue }
            # ("non lo so", "ich weiss es nicht": a thing the sentence only points at)
            if ($upos -eq 'PRON' -and $feats -like '*|Person=3|*' -and $feats -notlike '*|Case=Nom|*' -and $feats -notlike '*|Number=Plur|*') {
                if ($feats -like '*|Gender=Neut|*' -or $feats -notmatch '\|(Gender|Case)=') { continue }
                if (-not $verb) { $pointed = $true; continue }
            }
            $other = $true
            break
        }
        # ("pas compris" names nobody: the one who writes it is the one who did not understand)
        if ($other -or -not $denied -or -not $verb -or -not ($speaker -or $count -eq 2)) { continue }
        $example = "$(@(Get-LambekCategory -Language $name | ForEach-Object { $_.Examples } | Select-Object -First 1))"
        return [pscustomobject]@{ Language = $name; Reply = ($lexicon.Answer['Lost'] -f $example).Trim() }
    }
}
