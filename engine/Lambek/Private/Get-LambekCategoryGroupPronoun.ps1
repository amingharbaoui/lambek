function Get-LambekCategoryGroupPronoun {
    param([string[]] $Words, [string] $Language)

    # Where a pronoun of the third person in the plural stands in a sentence ("ils aboient", "aboient-ils", "do they
    # bark"), as the forms model reads it: the word, and whether it is joined to the one before it ("-ils"). One
    # read without a number is plural when the verb it goes with is ("zij blaffen"). One written with a capital
    # inside the sentence is said to the listener ("Sind Sie"), never of others
    $model = Get-LambekFormModel -Language $Language
    if (-not $model -or $Words.Count -eq 0) { return $null }
    $plain = @($Words | ForEach-Object { $_ -replace '^-+', '' })
    $tags = @($model.Read([string[]] $plain))
    if ($tags.Count -ne $plain.Count) { return $null }
    $plural = @($tags | Where-Object { "$($_.Upos)" -in 'VERB', 'AUX' -and "|$($_.Feats)|" -match '\|Number=Plur\|' }).Count -gt 0
    $found = @()
    for ($i = 0; $i -lt $plain.Count; $i++) {
        $word = $plain[$i]
        $joined = $false
        $elided = ''
        $read = $tags[$i]
        # (the part after an apostrophe: "qu'ils", the word before it cut short, kept as it was written)
        if ($word -match "^(?<cut>\p{L}+['\u2019])(?<rest>\p{L}+)$") {
            $elided = $Matches['cut']
            $alone = @($model.Read([string[]] @($Matches['rest'])))
            if ($alone.Count -ne 1) { continue }
            $read = $alone[0]
        }
        # (the last part of a word joined with "-": "aboient-ils", "sont-ils")
        elseif ($word -match '^[\p{L}]+(?:-[\p{L}]+)+$') {
            $last = ($word -split '-')[-1]
            $alone = @($model.Read([string[]] @($last)))
            if ($alone.Count -ne 1) { continue }
            $read = $alone[0]
            $joined = $true
        }
        if ("$($read.Upos)" -ne 'PRON') { continue }
        $feats = "|$($read.Feats)|"
        if ($feats -notmatch '\|Person=3\|' -or $feats -notmatch '\|PronType=Prs\|') { continue }
        # (or the word said next to it is plural, the verb it goes with: "blaffen zij", read as a noun or not)
        $next = @(foreach ($j in ($i - 1), ($i + 1)) { if ($j -ge 0 -and $j -lt $tags.Count -and "$($tags[$j].Upos)" -notin 'PRON', 'DET', 'PROPN' -and "|$($tags[$j].Feats)|" -match '\|Number=Plur\|') { $j } })
        if ($feats -match '\|Number=Sing\|' -or ($feats -notmatch '\|Number=Plur\|' -and -not $plural -and $next.Count -eq 0)) { continue }
        # (the one who does, never the one done to: "ils", "they", not "les", "them")
        if ($feats -match '\|Case=([\w,]+)\|' -and $Matches[1] -notmatch '(^|,)Nom(,|$)') { continue }
        if (-not $joined -and $i -gt 0 -and $word -cmatch '^\p{Lu}') { continue }
        $found += [pscustomobject]@{ At = $i; Joined = $joined; Elided = $elided; Gender = $(if ($feats -match '\|Gender=(\w+)\|') { $Matches[1] } else { '' }) }
    }
    # (one only: two say which is not said)
    if ($found.Count -ne 1) { return $null }
    return $found[0]
}
