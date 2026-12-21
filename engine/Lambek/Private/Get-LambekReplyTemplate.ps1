function Get-LambekReplyTemplate {
    # The replies Lambek gives when it did not understand, and those it gives when it understood but cannot answer,
    # read from every language file: each one a pattern where what is filled in ({0}, {0:one|many}) may be anything
    [CmdletBinding()]
    param()

    $kinds = [ordered]@{
        # Not understood: nothing was read that Lambek can work with
        NotUnderstood = @('Answer.Unknown', 'Dialogue.Say.Question', 'Dialogue.Say.Other', 'Dialogue.Say.Report', 'Dialogue.Say.WhoIs')
        # Understood, and said honestly that it cannot be answered from what was told
        Abstained     = @('Dialogue.Say.NotKnown', 'Dialogue.Say.NotTold', 'Dialogue.Say.NothingTold', 'Dialogue.Say.OnlyIf', 'Dialogue.Say.OnlyIfQuoted',
            'Dialogue.Say.WhyNothing', 'Dialogue.Say.ConditionalOrder', 'Answer.Define.Unknown', 'Dialogue.Categories.Unknown', 'Dialogue.Categories.Conflict', 'Dialogue.Categories.Imagine.Unknown',
            # what the router of acts knows Lambek cannot do: a story or advice, an order for elsewhere, a language not read yet
            'Answer.Open', 'Answer.Elsewhere', 'Answer.Foreign',
            # a problem where nothing told fixes what is asked ("il manque une information")
            'Dialogue.Problems.Missing',
            # proved, but on a source that was wrong more often than right when it was checked
            'Dialogue.Say.Untrusted')
        # A question back before going on: safe, but nothing was answered yet
        Asked         = @('Answer.NeedOne', 'Answer.NeedMany', 'GuessQuestion', 'GuessOpenQuestion', 'RephraseQuestion', 'SentenceQuestion',
            'AmbiguityQuestion', 'AmbiguityQuestion3')
    }

    $templates = [System.Collections.Generic.List[object]]::new()
    # (and the dialogues Lambek learned, under Dialogue as in a language file: Data/Forms/<language>.dialogue.json)
    $files = @(Get-ChildItem -Path (Join-Path $PSScriptRoot '../Data/Languages') -Filter '*.json' | Sort-Object Name)
    $files += @(Get-ChildItem -Path (Join-Path $PSScriptRoot '../Data/Forms') -Filter '*.dialogue.json' | Sort-Object Name)
    foreach ($file in $files) {
        $data = Get-Content -LiteralPath $file.FullName -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable
        if ($file.Name -like '*.dialogue.json') { $data = @{ Dialogue = $data['Dialogue'] } }
        foreach ($kind in $kinds.Keys) {
            foreach ($path in $kinds[$kind]) {
                $value = $data
                foreach ($part in $path -split '\.') {
                    if ($value -is [System.Collections.IDictionary] -and $value.Contains($part)) { $value = $value[$part] } else { $value = $null; break }
                }
                foreach ($text in @($value | Where-Object { $_ -is [string] -and -not [string]::IsNullOrWhiteSpace($_) })) {
                    # Said with vous, and with tu when the user says tu
                    $forms = @($text)
                    if ($file.BaseName -eq 'fr') { $forms += [LambekSpeech]::Familiar($text, (Get-LambekDictionary -Language 'fr')) }
                    foreach ($form in @($forms | Select-Object -Unique)) {
                        # What is filled in is not known in advance: anything may stand there
                        $pattern = [regex]::Escape((ConvertTo-LambekBenchText -Text $form)) -replace '\\\{\d+(:[^}]*)?\}', '.*'
                        # (a small word before what is filled in may lose its vowel to it: "si {1}" said "s'il neige")
                        $pattern = $pattern -replace '(?<![\p{L}])(\p{L})([aeiouy])\\ \.\*', '$1(?:$2\ |'').*'
                        $templates.Add([pscustomobject]@{ Kind = $kind; Key = $path; Language = ($file.Name -split '\.')[0]; Pattern = [regex]::new("^$pattern", 'Singleline') })
                    }
                }
            }
        }
    }
    return , $templates.ToArray()
}
