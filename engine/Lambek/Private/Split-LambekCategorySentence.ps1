function Split-LambekCategorySentence {
    param([string] $Text, [string] $Language)

    # The sentences of the message, each as written, in its plain form, and whether it asks. A sentence with anything
    # but words (a number, a path, a file) is no general rule: the whole message is left to the rest of Lambek
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    # (a word that opens a sentence only to join it to the one before: "et", "aber"; never the first of the two words
    # that say not of both, "weder", "ni", which belongs to the sentence)
    $marks = Get-LambekNeitherWord -Language $Language
    $neither = @(if ($marks) { $marks.Neither })
    $lead = @($data['Lead'] | Where-Object { $_ -and (ConvertTo-LambekNormalizedText -Text "$_").ToLowerInvariant() -notin $neither } | ForEach-Object { [regex]::Escape("$_") })
    # (the words that take back what was told, the longest first: "non, en fait", "I was wrong")
    $taking = @($data['Corrections'] | Where-Object { $_ } | Sort-Object { -"$_".Length }, { "$_" } | ForEach-Object { [regex]::Escape("$_") -replace '\\ ', '\s+' })
    $opening = @($data['Actually'] | Where-Object { $_ } | Sort-Object { -"$_".Length }, { "$_" } | ForEach-Object { [regex]::Escape("$_") -replace '\\ ', '\s+' })
    $sentences = [System.Collections.Generic.List[object]]::new()
    foreach ($part in [regex]::Split($Text.Trim(), '(?<=[.!?;])\s+')) {
        $original = $part.Trim()
        if (-not $original) { continue }
        $question = $original -match '\?\s*$'
        # (a mark that opens a sentence is no word of it: the inverted one of Spanish; an apostrophe is a letter's)
        $plain = (($original -replace '[.!?;]+\s*$', '') -replace "^[\p{Po}-['\u2019]]+", '').Trim()
        if ($lead.Count -gt 0) { $plain = [regex]::Replace($plain, "(?i)^(?:$($lead -join '|'))\s*,?\s+", '') }
        # "non, en fait Tom est un chien", "correction : Tom est un chien, pas un chat": what follows the words that take
        # something back is told in its place (Find-LambekCategoryTakenBack)
        $correcting = $false
        if (-not $question -and $taking.Count -gt 0) {
            # (marked off as such: "no, actually", "correction :"; "no dog is a cat" takes nothing back)
            $taken = [regex]::Match($plain, "(?i)^(?:(?:$($taking -join '|'))\s*[,:]\s*)+(?:(?:$($taking -join '|'))\s+)?")
            if ($taken.Success -and $taken.Length -lt $plain.Length) {
                $plain = $plain.Substring($taken.Length)
                if ($lead.Count -gt 0) { $plain = [regex]::Replace($plain, "(?i)^(?:$($lead -join '|'))\s*,?\s+", '') }
                # ("nein, eigentlich ist Rex eine Katze": the verb before the one it is about, read where a sentence
                # alone says it)
                $plain = Resolve-LambekCategoryFronted -Text $plain -Language $Language
                $correcting = $true
            }
        }
        # (or opened by the words the language says where English says "actually", with no comma after them too: "en
        # fait Tom est un chien", "eigentlich ist Rex eine Katze"; the verb said before the one it is about, after them,
        # read where a sentence alone says it)
        if (-not $question -and $opening.Count -gt 0) {
            $opened = [regex]::Match($plain, "(?i)^(?:$($opening -join '|'))(?:\s*[,:]\s*|\s+)")
            if ($opened.Success -and $opened.Length -lt $plain.Length) {
                $plain = Resolve-LambekCategoryFronted -Text $plain.Substring($opened.Length) -Language $Language
                $correcting = $true
            }
        }
        if ($correcting) {
            $parts = @(Split-LambekCategoryCorrection -Text $plain -Language $Language)
            if ($parts.Count -gt 0) {
                foreach ($said in $parts) { $sentences.Add([pscustomobject]@{ Text = $said; Original = $said; Question = $false; Correcting = $true }) }
                continue
            }
            # (what is told in the place of what was told is kept without the words that took it back: "Alice croit que
            # Rex est blanc", not "en fait, Alice croit...")
            $original = $plain
        }
        # (a list of names, "Rex, Max et Tom": its commas say what the word joining the last two says, "Rex et Max et
        # Tom"; its first word opening the sentence only when the forms model reads it a name, never "Normalement, Rex
        # et Max")
        $plain = ConvertTo-LambekCategoryList -Text $plain -Language $Language
        # (a comma only marks a pause: "normalement, les oiseaux volent")
        $plain = (($plain -replace ',', ' ') -replace '\s+', ' ').Trim()
        # (a name may have figures in it, "the XR-200", "le PC-6082"; a figure alone is a number, for the rest of Lambek)
        if (-not $plain -or -not (Test-LambekCategoryWording -Text $plain)) { return @() }
        $sentences.Add([pscustomobject]@{ Text = $plain; Original = ($original -replace '[.;]+\s*$', '').Trim(); Question = $question; Correcting = $correcting })
    }
    return $sentences.ToArray()
}
