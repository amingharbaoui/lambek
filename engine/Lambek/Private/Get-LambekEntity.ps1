function Get-LambekEntity {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text
    )

    $entities = [System.Collections.Generic.List[object]]::new()
    $remainder = $Text

    $numbersRead = $false
    $language = $null
    foreach ($rule in Get-LambekEntityRule) {
        # The rules of a language file only read a sentence of that language
        if ($rule.ContainsKey('Language')) {
            if ($null -eq $language) { $language = Get-LambekLanguage -Tokens @(Get-LambekLanguageToken -Text $Text) }
            if ($rule['Language'] -ne $language) { continue }
        }
        # Numbers said in words ("deux jours", "three GB") are numbers for every rule that reads quantities
        if (-not $numbersRead -and $rule.Priority -ge 50) {
            $remainder = ConvertTo-LambekDigit -Text $remainder
            $numbersRead = $true
        }
        $found = [regex]::Matches($remainder, $rule.Pattern)

        for ($i = $found.Count - 1; $i -ge 0; $i--) {
            $match = $found[$i]

            # Value
            switch ($rule.Kind) {
                'number' {
                    $value = ConvertTo-LambekNumber -Text $match.Groups['v'].Value
                }
                'unit' {
                    $number = ConvertTo-LambekNumber -Text $match.Groups['n'].Value
                    $unit = ConvertTo-LambekNormalizedText -Text $match.Groups['u'].Value
                    $value = [long] [math]::Round($number * $rule.Units[$unit])
                }
                'duration' {
                    $number = ConvertTo-LambekNumber -Text $match.Groups['n'].Value
                    $unit = ConvertTo-LambekNormalizedText -Text $match.Groups['u'].Value
                    $value = [timespan]::FromSeconds($number * $rule.Units[$unit])
                }
                'lower' {
                    $value = $match.Groups['v'].Value.ToLowerInvariant()
                }
                'extension' {
                    # "pdf files", "les pdf": a word the machine knows as a file extension, and no word of the languages
                    $word = $match.Groups['v'].Value.ToLowerInvariant()
                    $value = ".$word"
                    if (-not (Test-LambekKnownExtension -Extension $value) -or (Test-LambekLanguageWord -Word $word)) { $value = $null }
                }
                'order' {
                    # "most recent", "plus recents": one of the orders the pack names (newest, oldest, largest...)
                    $said = (ConvertTo-LambekNormalizedText -Text $match.Groups['v'].Value) -replace '\s+', ' '
                    $value = $rule.Orders[$said]
                }
                'path' {
                    # A question mark or an exclamation mark after the path ends the sentence, not the path
                    $value = Expand-LambekPath -Text ($match.Groups['v'].Value -replace '(?<=.)[?!]+$', '')
                }
                default {
                    $value = $match.Groups['v'].Value
                    # "Stop a process and wait": a small word of the language of the sentence is no name
                    if ($rule.Kind -eq 'text') {
                        if ($null -eq $language) { $language = Get-LambekLanguage -Tokens @(Get-LambekLanguageToken -Text $Text) }
                        if ($language -and (Get-LambekLexicon -Language $language).StopWords.Contains((ConvertTo-LambekNormalizedText -Text $value))) { $value = $null }
                        # (nor is a word for doing it again: "start the service again")
                        elseif ($language -and (ConvertTo-LambekNormalizedText -Text $value) -in @((Get-LambekLexicon -Language $language).FollowUp['Again'])) { $value = $null }
                    }
                    # "the scheduled task", "the task Backup": a word a pack says about what follows it is not a name
                    if ($rule.Kind -eq 'text' -and $null -ne $value) {
                        $rest = $remainder.Substring($match.Index + $match.Length)
                        $next = [regex]::Match($rest, "^\s*(?:`u{1}(?<mark>.)`u{1}|(?<word>\p{L}+))")
                        if ($next.Groups['mark'].Success) {
                            $head = "_$($entities[[int] [char] $next.Groups['mark'].Value - 0xE000].Type)_"
                            if (Test-LambekModifier -Word $value -Head $head -Apposed) { $value = $null }
                        }
                        elseif ($next.Success -and (Test-LambekModifier -Word $value -Head $next.Groups['word'].Value)) { $value = $null }
                    }
                }
            }

            # A match the rule turns down stays as text
            if ($null -eq $value) { continue }

            $entity = [pscustomobject]@{
                Type  = $rule.Name
                Raw   = $match.Value
                Value = $value
            }
            $entities.Add($entity)

            # Replace with a numbered mark first, so entities can be put back in text order
            $mark = " `u{1}$([char] (0xE000 + $entities.Count - 1))`u{1} "
            $remainder = $remainder.Remove($match.Index, $match.Length).Insert($match.Index, $mark)
        }
    }

    # Entities in the order they appear, then marks become tags like _path_
    $ordered = [System.Collections.Generic.List[object]]::new()
    foreach ($found in [regex]::Matches($remainder, "`u{1}(.)`u{1}")) {
        $ordered.Add($entities[[int] [char] $found.Groups[1].Value - 0xE000])
    }
    $remainder = [regex]::Replace($remainder, "`u{1}(.)`u{1}", {
            param($found)
            "_$($entities[[int] [char] $found.Groups[1].Value - 0xE000].Type)_"
        })

    return [pscustomobject]@{
        Entities  = $ordered.ToArray()
        Remainder = ($remainder -replace '\s+', ' ').Trim()
    }
}
