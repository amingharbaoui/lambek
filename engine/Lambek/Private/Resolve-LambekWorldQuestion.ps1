function Get-LambekPropertyName {
    # The names Wikidata gives the properties Lambek read (Data/Knowledge/wikidata.properties.tsv, written by
    # tools/Get-LambekFacts.ps1): for each language, each name as words are compared (no accents, no case), with the
    # property it names and whether it is its label. Read once; nothing when the file is not there
    param([string] $Language)
    if ($null -eq $script:PropertyNames) {
        $script:PropertyNames = @{}
        $path = Join-Path $PSScriptRoot '../Data/Knowledge/wikidata.properties.tsv'
        if (Test-Path -LiteralPath $path -PathType Leaf) {
            $small = @{}
            foreach ($line in [IO.File]::ReadAllLines($path)) {
                if (-not $line -or $line.StartsWith('#')) { continue }
                $parts = $line -split "`t"
                if ($parts.Count -lt 4) { continue }
                $plain = [LambekFacts]::Plain($parts[3])
                # (a name of three letters or more that is no small word of the language: "in", "by", "con", "avec"
                # are other names of properties too, and name nothing in a question)
                if (-not $plain -or $plain.Length -lt 3) { continue }
                # (the names of a country's own way of the language are the language's: "pt-br" is "pt")
                $parts[1] = ($parts[1] -split '-')[0]
                if ($parts[1] -notin @(Get-LambekAvailableLanguage)) { continue }
                if (-not $small.ContainsKey($parts[1])) { $small[$parts[1]] = Get-LambekLexicon -Language $parts[1] }
                $words = $small[$parts[1]]
                if ($words -and @($plain -split ' ' | Where-Object { -not ($words.StopWords.Contains($_) -or $words.GrammarWords.Contains($_)) }).Count -eq 0) { continue }
                if (-not $script:PropertyNames.ContainsKey($parts[1])) { $script:PropertyNames[$parts[1]] = [System.Collections.Generic.List[object]]::new() }
                $script:PropertyNames[$parts[1]].Add([pscustomobject]@{ Property = $parts[0]; Plain = $plain; Label = $parts[2] -eq 'label'; Name = $parts[3] })
            }
        }
    }
    if ($script:PropertyNames.ContainsKey($Language)) { return $script:PropertyNames[$Language].ToArray() }
    return @()
}

function Test-LambekWorldTold {
    # Whether the user said something of that name (in this conversation or another): what they said is answered
    # from what they said, never from Wikidata ("Paul est le frere de Julie", then "qui est le frere de Julie ?")
    param([string] $Name)
    $plain = " $([LambekFacts]::Plain($Name)) "
    if ($plain.Trim().Length -eq 0) { return $false }
    $told = @((Get-LambekTold).ToArray()) + @((Get-LambekToldJournal).ToArray())
    foreach ($entry in $told) {
        $text = $(if ($entry -is [System.Collections.IDictionary]) { $entry['Text'] } elseif ($entry.PSObject.Properties['Text']) { $entry.Text } else { $null })
        if ($text -and " $([LambekFacts]::Plain("$text")) ".Contains($plain)) { return $true }
    }
    return $false
}

function Resolve-LambekWorldQuestion {
    <#
    .SYNOPSIS
        A question about one thing of the world, in any of Lambek's languages, answered from what Lambek read in
        Wikidata: the one thing it names, the one property it asks with the name Wikidata gives that property in the
        language ("Regisseur", "director", "realizador"), and the values. Nothing when the question asks more than that
        (a count, the first or the most of something, a comparison, "not", two things at once): those are not read yet,
        and nothing is said rather than something wrong.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Text,

        [string] $Language
    )

    if (-not $Language) { $Language = Get-LambekLanguage -Tokens @(Get-LambekLanguageToken -Text $Text) -Text $Text -Forms }
    if (-not $Language) { return $null }
    $names = @(Get-LambekPropertyName -Language $Language)
    if ($names.Count -eq 0) { return $null }
    $base = Get-LambekFactBase -Language $Language
    if (-not $base) { return $null }

    # A question that asks for something: a word its treebanks read as asking (PronType=Int), or one the language
    # learned to open questions with. A question answered yes or no is not read here
    $model = Get-LambekFormModel -Language $Language
    $words = @("$Text" -split '[^\p{L}\p{N}]+' | Where-Object { $_ })
    if ($words.Count -lt 2 -or -not $model) { return $null }
    $readings = @($model.Read([string[]] $words))
    $lexicon = Get-LambekLexicon -Language $Language
    $asking = @()
    if ($lexicon.Dialogue) { $asking = @($lexicon.Dialogue['QuestionStarts']) + @($lexicon.Dialogue['Asked']) + @($lexicon.Dialogue['AskWhat']) + @($lexicon.Dialogue['AskWhere']) }
    $asks = $false
    $askAt = @()
    # (or the first word, a pronoun or an adverb that asks or tells which, of a sentence with a question mark: "Chi")
    $marked = "$Text".TrimEnd() -match '[?\uFF1F]$'
    # (how many: a count is not read here)
    $howMany = @()
    if ($lexicon.Dialogue -and $lexicon.Dialogue['General']) { $howMany += @($lexicon.Dialogue['General']['HowMany']) }
    if ($lexicon.PSObject.Properties['HowMany']) { $howMany += @($lexicon.HowMany) }
    $plainText = " $([LambekFacts]::Plain($Text)) "
    if (@($howMany | Where-Object { $_ -and $plainText.Contains(" $([LambekFacts]::Plain($_)) ") }).Count -gt 0) { return $null }
    # (a number or a rank said in words: "the second", "deuxieme volet")
    if ([LambekNumberWords]::Digitize("$Text", $Language) -match '\d') { return $null }
    for ($r = 0; $r -lt $readings.Count; $r++) {
        $form = ConvertTo-LambekNormalizedText -Text "$($readings[$r].Form)"
        # (the word that asks comes first, or second after a preposition: "Who", "De quel")
        if ($r -le 1 -and ("$($readings[$r].Feats)" -match 'PronType=Int' -or $form -in $asking)) { $asks = $true; $askAt += $r }
        if ($r -eq 0 -and $marked -and "$($readings[$r].Feats)" -match 'PronType=(Int|Rel)') { $asks = $true; $askAt += $r }
        # (more than one thing asked of it: the first, the most, more than, a number, not, two things joined)
        if ("$($readings[$r].Feats)" -match 'Degree=(Sup|Cmp)|NumType=Ord|Polarity=Neg' -or "$($readings[$r].Upos)" -in 'NUM', 'CCONJ' -or $form -match '^\d') { return $null }
    }
    if (-not $asks) { return $null }
    # (where: a place is asked, never the value of another property: "De onde e o diretor de Maligno?")
    $where = @()
    if ($lexicon.Dialogue) { $where = @($lexicon.Dialogue['AskWhere'] | Where-Object { $_ }) }
    $whereWords = @($where | ForEach-Object { [LambekFacts]::Plain($_) })
    if (@([LambekFacts]::Plain($Text) -split ' ' | Where-Object { $_ -and $_ -in $whereWords }).Count -gt 0) { return $null }

    # The property asked, by the name Wikidata gives it in the language, the longest name first; one property only
    $plain = [LambekFacts]::Plain($Text)
    $tokens = @($plain -split ' ' | Where-Object { $_ })
    $cues = [System.Collections.Generic.List[object]]::new()
    foreach ($name in $names) {
        $parts = @($name.Plain -split ' ')
        for ($i = 0; $i + $parts.Count -le $tokens.Count; $i++) {
            if ((($tokens[$i..($i + $parts.Count - 1)]) -join ' ') -ceq $name.Plain) { $cues.Add([pscustomobject]@{ Property = $name.Property; Start = $i; Length = $parts.Count; Name = $name.Name }) }
        }
    }
    if ($cues.Count -eq 0) { return $null }
    # (a shorter name inside a longer one found at the same place is no name of its own)
    $kept = @($cues | Where-Object { $c = $_; -not @($cues | Where-Object { $_.Length -gt $c.Length -and $_.Start -le $c.Start -and $_.Start + $_.Length -ge $c.Start + $c.Length }) })
    $properties = @($kept | ForEach-Object Property | Select-Object -Unique)
    if ($properties.Count -ne 1) { return $null }
    $property = $properties[0]

    # The one thing it is asked of: a name the question holds outside the name of the property, the better known
    # thing it names clearly first; a first name alone, two things, or two things equally known, and nothing is said
    $mentions = @($base.Find($plain) | Where-Object {
            $m = $_
            -not $m.Given -and @($kept | Where-Object { $_.Start -lt $m.Start + $m.Length -and $m.Start -lt $_.Start + $_.Length }).Count -eq 0 -and
            # (a small word of the language names nothing here: "von", "de", nor a word its treebanks read as one, the
            # word that asks, a verb to be, an article: "who", "est", "the")
            @("$($m.Name)" -split ' ' | Where-Object { -not ($lexicon.StopWords.Contains($_) -or $lexicon.GrammarWords.Contains($_)) }).Count -gt 0 -and
            ($tokens.Count -ne $readings.Count -or @($m.Start..($m.Start + $m.Length - 1) | Where-Object { "$($readings[$_].Upos)" -notin 'PRON', 'AUX', 'DET', 'ADP', 'CCONJ', 'SCONJ', 'PART' }).Count -gt 0)
        })
    # (the longest name at each place, and no name inside another)
    $mentions = @($mentions | Where-Object { $m = $_; -not @($mentions | Where-Object { $_ -ne $m -and $_.Length -gt $m.Length -and $_.Start -le $m.Start -and $_.Start + $_.Length -ge $m.Start + $m.Length }) })
    $spans = @($mentions | ForEach-Object { "$($_.Start)|$($_.Length)" } | Select-Object -Unique)
    $propertyName = @($names | Where-Object { $_.Property -eq $property -and $_.Label } | ForEach-Object Name | Select-Object -First 1)
    if ($propertyName.Count -eq 0) { $propertyName = @($kept[0].Name) }
    if ($spans.Count -eq 0) {
        # A thing Lambek does not know: the words left outside the name of the property, if they are one name (the
        # words that ask, small words and words that name nothing left out), looked for in Wikidata by that name only
        $left = @(for ($i = 0; $i -lt $tokens.Count; $i++) {
                $inCue = @($kept | Where-Object { $_.Start -le $i -and $i -lt $_.Start + $_.Length }).Count -gt 0
                $small = $lexicon.StopWords.Contains($tokens[$i]) -or $lexicon.GrammarWords.Contains($tokens[$i]) -or $tokens[$i] -in $asking -or
                ($tokens.Count -eq $readings.Count -and "$($readings[$i].Upos)" -in 'PRON', 'AUX', 'DET', 'ADP', 'CCONJ', 'SCONJ', 'PART')
                if (-not $inCue -and -not $small) { $i }
            })
        if ($left.Count -eq 0 -or $tokens.Count -ne $words.Count -or ($left[-1] - $left[0] + 1) -ne $left.Count) { return $null }
        # (a name is written with a capital: a common noun left over names no thing)
        if (@($left | Where-Object { $words[$_] -cnotmatch '^\p{Lu}' -and $words[$_] -notmatch '^\d' }).Count -gt 0) { return $null }
        $name = ($words[$left[0]..$left[-1]]) -join ' '
        if (Test-LambekWorldTold -Name $name) { return $null }
        $online = Get-LambekWorldOnline -Name $name -Property $property -Language $Language
        if (-not $online -or $online.Values.Count -gt 10) { return $null }
        return ConvertTo-LambekWorldReply -Language $Language -Thing $online.Label -Id $online.Id -Property $property -PropertyName $propertyName[0] -Values $online.Values -Day $online.Day -Online
    }
    if ($spans.Count -ne 1) { return $null }
    # (a noun, an adjective or a verb outside the property and the thing asks something more of it: "the tallest
    # building of the capital of China", "when did the director of Jaws die?")
    if ($tokens.Count -eq $readings.Count) {
        $more = @(for ($i = 0; $i -lt $tokens.Count; $i++) {
                $inCue = @($kept | Where-Object { $_.Start -le $i -and $i -lt $_.Start + $_.Length }).Count -gt 0
                $inThing = $mentions[0].Start -le $i -and $i -lt $mentions[0].Start + $mentions[0].Length
                if (-not $inCue -and -not $inThing -and $i -notin $askAt -and "$($readings[$i].Upos)" -in 'NOUN', 'ADJ', 'PROPN', 'VERB' -and -not ($lexicon.StopWords.Contains($tokens[$i]) -or $lexicon.GrammarWords.Contains($tokens[$i]))) { $i }
            })
        if ($more.Count -gt 0) { return $null }
    }
    if (Test-LambekWorldTold -Name "$($mentions[0].Name)") { return $null }
    $things = @($mentions[0].Things)
    if ($things.Count -eq 0) { return $null }
    if ($things.Count -gt 1 -and $things[1].Links * 2 -gt $things[0].Links) { return $null }
    $thing = $things[0]

    # Its values, else the things whose value it is ("what did Nolan direct?"), ten at most
    # (never the thing itself: "The Witcher -> series -> The Witcher" answers nothing asked)
    $self = $thing.Label($Language)
    $values = @($thing.Values($property) | Where-Object { $_.Value -cne $thing.Id } | ForEach-Object {
            $value = $_.Value
            $named = $base.Thing($value)
            if ($named) { $named.Label($Language) } elseif ($value -notmatch '^Q\d+$') { $value }
        } | Where-Object { $_ -and $_ -cne $self } | Select-Object -Unique)
    $inverse = $false
    # (a property the slice does not hold for that thing: asked to Wikidata by the id of the thing only)
    if ($values.Count -eq 0 -and @($thing.Values($property)).Count -eq 0) {
        $online = Get-LambekWorldOnline -Id $thing.Id -Property $property -Language $Language
        if ($online) {
            $said = @($online.Values | Where-Object { $_ -cne $self })
            if ($said.Count -gt 0 -and $said.Count -le 10) {
                return ConvertTo-LambekWorldReply -Language $Language -Thing $self -Id $thing.Id -Property $property -PropertyName $propertyName[0] -Values $said -Day $online.Day -Online
            }
        }
    }
    # (the one thing whose value it is, only one: "which building of the series Harry Potter..." asks one of many)
    if ($values.Count -eq 0) {
        $values = @($base.Having($property, $thing.Id) | Where-Object { $_.Id -cne $thing.Id } | ForEach-Object { $_.Label($Language) } | Where-Object { $_ -and $_ -cne $self } | Select-Object -Unique)
        $inverse = $true
        if ($values.Count -ne 1) { return $null }
    }
    if ($values.Count -eq 0 -or $values.Count -gt 10) { return $null }

    ConvertTo-LambekWorldReply -Language $Language -Thing $self -Id $thing.Id -Property $property -PropertyName $propertyName[0] -Values $values -Day $base.Day -Inverse:$inverse
}

function ConvertTo-LambekWorldReply {
    # The answer, then the fact it comes from: the thing, the property, the values, and where and when it was read
    # (the slice of Wikidata Lambek carries, or Wikidata asked on that day)
    param([string] $Language, [string] $Thing, [string] $Id, [string] $Property, [string] $PropertyName, [string[]] $Values, [string] $Day, [switch] $Inverse, [switch] $Online)
    $answer = "$($Values -join ', ')."
    $shown = $(if ($Inverse) { "$($Values -join ', ') -> $PropertyName -> $Thing" } else { "$Thing -> $PropertyName -> $($Values -join ', ')" })
    $where = $(if ($Online) { "Wikidata, $Id, $Day" } elseif ($Day) { "Wikidata, $Day" } else { 'Wikidata' })
    [pscustomobject]@{
        Language = $Language
        Reply    = "$($answer.Substring(0, 1).ToUpperInvariant())$($answer.Substring(1))`n- $shown ($where)"
        Thing    = $Id
        Property = $Property
        Inverse  = [bool] $Inverse
        Online   = [bool] $Online
    }
}
