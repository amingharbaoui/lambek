function Get-LambekDroppedSpeaker {
    param([string] $Language, [string] $Person = '1')

    # The word a language that leaves the subject out says the speaker with as a subject, learned from its treebanks:
    # among the words learned for the speaker, the one seen only as a pronoun of the speaker alone, never as one the
    # verb is about ("yo", "io", "eu"; never "me", "mim"); nothing when there is none, or several. With the person 2, the
    # same among the words learned for the one spoken to ("tu")
    if ($null -eq $script:DroppedSpeaker) { $script:DroppedSpeaker = @{} }
    $cached = "$Language|$Person"
    if ($script:DroppedSpeaker.ContainsKey($cached)) { return $script:DroppedSpeaker[$cached] }
    $found = $null
    $model = Get-LambekFormModel -Language $Language
    if ($model) {
        $words = @((Get-LambekCategoryVocabulary -Language $Language).Data[$(if ($Person -eq '2') { 'Addressee' } else { 'Speaker' })] | Where-Object { $_ } | ForEach-Object { (ConvertTo-LambekNormalizedText -Text "$_").ToLowerInvariant() } | Select-Object -Unique)
        # (each form its treebanks wrote, with its accents: Spanish "tu" is the pronoun with its accent, and "your" without)
        $plain = [System.Collections.Generic.HashSet[string]]::new([string[]] $words, [StringComparer]::Ordinal)
        $subjects = @(foreach ($form in @($model.Tags.Keys)) {
                if (-not $plain.Contains((ConvertTo-LambekNormalizedText -Text "$form").ToLowerInvariant())) { continue }
                $seen = @($model.Tags[$form])
                if ($seen.Count -eq 0) { continue }
                $fits = @($seen | Where-Object {
                        $tag = "|$($_.Substring($_.IndexOf('|') + 1))|"
                        $_ -like 'PRON|*' -and $tag -match "\|Person=$Person\|" -and $tag -match '\|Number=Sing\|' -and $tag -notmatch '\|(Poss|Clitic|Reflex)=Yes\|' -and
                        ($tag -match '\|Case=Nom\|' -or $tag -notmatch '\|Case=')
                    })
                if ($fits.Count -eq $seen.Count) { "$form" }
            })
        if ($subjects.Count -eq 1) { $found = $subjects[0] }
    }
    $script:DroppedSpeaker[$cached] = $found
    return $found
}
