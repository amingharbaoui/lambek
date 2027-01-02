function Get-LambekEntity {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text,

        # The language of the text when it is known (else it is told from its words, once a rule needs it)
        [AllowNull()]
        [AllowEmptyString()]
        [string] $Language
    )

    $entities = [System.Collections.Generic.List[object]]::new()
    $remainder = $Text

    $numbersRead = $false
    if (-not $Language) { [object] $Language = $null }
    $rules = @(Get-LambekEntityRule)
    # (the languages each kind of name has a learned rule in)
    $learned = @{}
    foreach ($rule in $rules) { if ($rule.ContainsKey('Unknown') -and $rule['Unknown']) { $learned["$($rule.Name)"] = @($learned["$($rule.Name)"]) + $rule['Language'] } }
    $apposed = $false
    foreach ($rule in $rules) {
        # Once the paths and the names with an extension are read: a name said right after its noun ("le dossier cours")
        if (-not $apposed -and $rule.Priority -gt 46) {
            $apposed = $true
            if (-not $language) { $language = Get-LambekLanguage -Tokens @(Get-LambekLanguageToken -Text $Text) }
            foreach ($name in @(Get-LambekApposedName -Text $remainder -Language $language -Entities $entities.ToArray() | Sort-Object Index -Descending)) {
                $entities.Add([pscustomobject]@{ Type = $name.Type; Raw = $name.Raw; Value = $name.Value })
                $remainder = $remainder.Remove($name.Index, $name.Length).Insert($name.Index, " `u{1}$([char] (0xE000 + $entities.Count - 1))`u{1} ")
            }
        }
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
                    # "quels services tournent ?", "which services run": after the noun a question word asks about, stands its
                    # verb, never a name
                    if ($null -ne $value -and $rule.Kind -eq 'text' -and $language) {
                        $asking = [regex]::Match($remainder.Substring(0, $match.Groups['v'].Index), '(?<word>\p{L}+)\s+\p{L}+\s+$')
                        if ($asking.Success -and (ConvertTo-LambekNormalizedText -Text $asking.Groups['word'].Value) -in @((Get-LambekLexicon -Language $language).Interrogatives)) { $value = $null }
                    }
                    # A rule learned in a language says where a name stands, not which words are none. Neither do the rules
                    # of a pack for a sentence of such a language ("die Services zeigen": no service is named "zeigen")
                    if ($null -ne $value -and $rule.Kind -eq 'text' -and $language -and $language -in $learned["$($rule.Name)"] -and
                        -not (Test-LambekNamed -Text $remainder -Word $value -Index $match.Groups['v'].Index -Language $language)) { $value = $null }
                    # "restart service spooler": the noun has its name after it, the verb before it is no second one
                    if ($null -ne $value -and $rule.Kind -eq 'text' -and $match.Index -eq 0) {
                        $named = [regex]::Match($remainder.Substring($match.Length), "^\s*\p{L}+\s+`u{1}(?<mark>.)`u{1}")
                        if ($named.Success -and $entities[[int] [char] $named.Groups['mark'].Value - 0xE000].Type -eq $rule.Name -and
                            (Test-LambekActionVerb -Word (ConvertTo-LambekNormalizedText -Text $value))) { $value = $null }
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
