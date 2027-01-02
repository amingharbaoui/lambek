function Read-LambekRequest {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Text,

        [Parameter(Mandatory)]
        [string] $Original,

        [string] $Language = 'auto'
    )

    $key = "read`n$Language`n$Text`n$Original"
    $kept = Get-LambekReadCopy -Key $key
    if ($kept) { return $kept }

    # "les images/videos", "pdf+docx": two things said together are read as "images et videos", never passed over
    $spoken = $Text
    $pair = '(?<![\p{L}\p{N}_\\/:.~%$+&-])\p{L}{2,}\p{N}?(?:[/+&]\p{L}{2,}\p{N}?)+(?![\p{L}\p{N}_\\/:+&-])(?!\.\p{L})'
    if ($Text -match $pair) {
        $tongue = $(if ($Language -ne 'auto') { $Language } else { Get-LambekLanguage -Tokens @(Get-LambekLanguageToken -Text $Text) })
        $lexicon = Get-LambekLexicon -Language $tongue
        if ($lexicon.Answer -and $lexicon.Answer['And']) {
            $and = " $($lexicon.Answer['And']) "
            $spoken = [regex]::Replace($Text, $pair, {
                    param($match)
                    $said = @($match.Value -split '[/+&]')
                    # (but "et/ou", "and/or", small words, stay as they are)
                    if (@($said | Where-Object { $lexicon.StopWords.Contains($_.ToLowerInvariant()) }).Count -gt 0) { return $match.Value }
                    # ("Documents/cours": a folder of the user and what is in it, unless both are kinds of files, "documents/images")
                    $folder = (Get-LambekKnownFolder).ContainsKey((ConvertTo-LambekNormalizedText -Text $said[0]))
                    if ($folder -and -not (Test-LambekPackThing -Word $said[1] -Language $tongue)) { return $match.Value }
                    return $said -join $and
                })
        }
    }

    # Entities
    $extraction = Get-LambekEntity -Text $spoken -Language $(if ($Language -ne 'auto') { $Language })

    # Normalization and tokens
    $normalized = ConvertTo-LambekNormalizedText -Text $extraction.Remainder
    $tokenization = Get-LambekToken -Text $normalized

    # Language
    $detectedLanguage = $Language
    if ($Language -eq 'auto') {
        $detectedLanguage = Get-LambekLanguage -Tokens $tokenization.Tokens
    }

    # Words of other languages inside the sentence, read in their own language
    $borrowed = Get-LambekBorrowedWord -Tokens $tokenization.Tokens -Language $detectedLanguage

    # Words, terms, and n-grams
    $words = @(ConvertTo-LambekBaseForm -Tokens $tokenization.Tokens -Language $detectedLanguage -Borrowed $borrowed)
    $origins = [ordered]@{}
    for ($i = 0; $i -lt $tokenization.Tokens.Count; $i++) {
        if ($borrowed.Contains($tokenization.Tokens[$i])) { $origins[$words[$i]] = $borrowed[$tokenization.Tokens[$i]] }
    }
    $terms = @(Select-LambekTerm -Words $words -Language $detectedLanguage)
    $nGrams = @(Get-LambekCharNGram -Terms $terms)

    # Hash
    $canonical = $terms -join ' '
    $hash = Get-LambekHash -Text "$detectedLanguage|$canonical"

    $request = [pscustomobject]@{
        PSTypeName  = 'Lambek.Request'
        Original    = $Original
        Language    = $detectedLanguage
        Borrowed    = $origins
        Normalized  = $normalized
        Tokenizer   = $tokenization.Tokenizer
        Tokens      = $tokenization.Tokens
        # (the words joined by hyphens, not read: an order asks what they mean before it is done)
        Joined      = @($tokenization.Joined)
        Corrections = @()
        Words       = $words
        Terms       = $terms
        CharNGrams  = $nGrams
        Entities    = $extraction.Entities
        Canonical   = $canonical
        Hash        = $hash
    }
    $script:ReadCache[$key] = $request
    return $request.PSObject.Copy()
}
