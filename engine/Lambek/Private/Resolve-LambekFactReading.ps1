function Resolve-LambekFactReading {
    # One fact: only when every word of the question is read: the question word, the words of one fact, the name of
    # one thing, and small words. A word left over ("the largest", "and Italy", "in 1500") and nothing is said: what is
    # asked is then more than one fact. Pin: the name of a thing already known (found by a question around this one:
    # "ou est ne [l'auteur de Germinal]"), which names that thing only
    param([string] $Plain, [bool] $Asked, [string[]] $Languages, [string] $PinName, [object] $Pin, [string] $Text)

    $base = Get-LambekFactBase
    $plain = $Plain
    $asked = $Asked
    $all = @($plain -split ' ' | Where-Object { $_ })
    if ($all.Count -eq 0) { return $null }
    $mentions = @($base.Find($plain) | ForEach-Object {
            if ($Pin -and $_.Name -ceq $PinName) { [LambekNameMention] @{ Start = $_.Start; Length = $_.Length; Name = $_.Name; Things = [LambekThing[]] @($Pin); Surname = $false } }
            elseif ($Pin -and $_.Surname) { }
            else { $_ }
        })
    if ($mentions.Count -eq 0) { return $null }

    foreach ($language in $Languages) {
        $facts = (Get-LambekLexicon -Language $language).Facts
        # Asking and thanking around the question are not the question ("dis-moi", "s'il te plait")
        $from = 0
        $to = $all.Count
        foreach ($pass in 1..2) {
            $open = @(Find-LambekFactSpan -Words $all -Phrases @($facts['Openers']) -From $from -To $to -Before ($from + 1))
            if ($open.Count -gt 0) { $from += $open[0].Length }
            $close = @(Find-LambekFactSpan -Words $all -Phrases @($facts['Closers']) -From ([math]::Max($from, $to - 3)) -To $to | Where-Object { $_.Start + $_.Length -eq $to })
            if ($close.Count -gt 0) { $to = $close[0].Start }
        }
        if ($to -le $from) { continue }
        $words = [string[]] @($all[$from..($to - 1)])

        # The question word, at the start or at the end ("Mozart est ne ou ?")
        $kind = $null
        $question = $null
        foreach ($name in @($facts['Questions'].Keys | Sort-Object)) {
            foreach ($at in @(0, -1)) {
                $spans = @(Find-LambekFactSpan -Words $words -Phrases @($facts['Questions'][$name]))
                $span = $(if ($at -eq 0) { @($spans | Where-Object Start -EQ 0) } else { @($spans | Where-Object { $_.Start + $_.Length -eq $words.Count }) }) | Sort-Object Length -Descending | Select-Object -First 1
                if ($span -and (-not $question -or $span.Length -gt $question.Length)) { $kind = $name; $question = $span }
            }
        }
        if (-not $question -and -not $asked) { continue }
        $fillers = [System.Collections.Generic.HashSet[string]]::new([string[]] @($facts['Fillers']), [StringComparer]::Ordinal)
        # (a name made sure by the one it belongs to: "l'album Folklore de Taylor Swift")
        $named = $mentions
        if (-not $Pin -and $facts.Contains('Query')) { $named = @(@(Get-LambekFactOwned -Mentions $mentions -Words $all -Facts $facts -Language $language) + $mentions) }

        $candidates = [System.Collections.Generic.List[object]]::new()
        foreach ($relation in @($facts['Relations'])) {
            $inverse = $relation.Contains('Inverse') -and $relation['Inverse']
            $cues = @(Find-LambekFactSpan -Words $words -Phrases @($relation['Cues']))
            foreach ($cue in @($cues | Select-Object -First 1)) {
                foreach ($mention in $named) {
                    $start = $mention.Start - $from
                    if ($start -lt 0 -or $start + $mention.Length -gt $words.Count) { continue }
                    # (the name is not the word of the fact, nor the question word)
                    if (@($cues | Where-Object { -not ($start -lt $_.Start + $_.Length -and $_.Start -lt $start + $mention.Length) }).Count -eq 0) { continue }
                    if ($question -and $start -lt $question.Start + $question.Length -and $question.Start -lt $start + $mention.Length) { continue }
                    $things = @($mention.Things | Where-Object { $thing = $_; @($relation['Subject'] | Where-Object { $thing.Is($_) }).Count -gt 0 })
                    if ($things.Count -eq 0) { continue }
                    # A name of one word that is also a word of the question is that word ("est", "capitale")
                    if ($mention.Length -eq 1 -and $fillers.Contains($mention.Name)) { continue }

                    # Every word is read: the question word, the fact, the name, the kind of thing named, small words;
                    # in a yes-no question, the name of the value asked about too
                    $read = [bool[]]::new($words.Count)
                    foreach ($span in @($question, [pscustomobject]@{ Start = $start; Length = $mention.Length }) | Where-Object { $_ }) {
                        for ($k = $span.Start; $k -lt $span.Start + $span.Length; $k++) { $read[$k] = $true }
                    }
                    # (every word of the fact: "quelle langue parle-t-on")
                    foreach ($span in $cues) {
                        if ($span.Start -lt $start + $mention.Length -and $start -lt $span.Start + $span.Length) { continue }
                        for ($k = $span.Start; $k -lt $span.Start + $span.Length; $k++) { $read[$k] = $true }
                    }
                    $nouns = @()
                    foreach ($subject in @($relation['Subject'])) { $nouns += @($facts['Kinds'][$subject]) }
                    if ($relation.Contains('Kind')) { $nouns += @($relation['Kind']) }
                    $needs = @()
                    if ($relation.Contains('Needs')) { $needs = @($relation['Needs']) }
                    foreach ($span in @(Find-LambekFactSpan -Words $words -Phrases (@($nouns) + @($needs)))) {
                        for ($k = $span.Start; $k -lt $span.Start + $span.Length; $k++) { $read[$k] = $true }
                    }
                    if ($needs.Count -gt 0 -and @(Find-LambekFactSpan -Words $words -Phrases $needs).Count -eq 0 -and $kind -ne 'country') { continue }
                    $object = $null
                    $left = @(for ($k = 0; $k -lt $words.Count; $k++) { if (-not $read[$k] -and -not $fillers.Contains($words[$k])) { $k } })
                    if ($left.Count -gt 0 -and -not $inverse -and $kind -in $null, 'yesno') {
                        # Yes or no: "Paris est-elle la capitale de la France ?", the rest is the value asked about (not
                        # after "quand" or "ou": "quand est mort le peintre de la Joconde ?" asks no yes or no)
                        $other = @($named | Where-Object {
                                $_.Start - $from -le $left[0] -and $_.Start - $from + $_.Length -gt $left[-1] -and -not $_.Surname -and
                                ($_.Start - $from + $_.Length -le $start -or $_.Start - $from -ge $start + $mention.Length)
                            } | Sort-Object Length -Descending | Select-Object -First 1)
                        if ($other.Count -eq 0) { continue }
                        for ($k = $other[0].Start - $from; $k -lt $other[0].Start - $from + $other[0].Length; $k++) { $read[$k] = $true }
                        $left = @(for ($k = 0; $k -lt $words.Count; $k++) { if (-not $read[$k] -and -not $fillers.Contains($words[$k])) { $k } })
                        if ($left.Count -gt 0) { continue }
                        $object = $other[0]
                    }
                    elseif ($left.Count -gt 0) { continue }
                    $wanted = $kind
                    if ($object) { $wanted = 'yesno' }
                    elseif (-not $wanted -or $wanted -eq 'yesno') { $wanted = 'what' }
                    if ($wanted -notin @($relation['Asks'])) { continue }
                    $objectStart = $(if ($object) { $object.Start - $from } else { -1 })
                    $candidates.Add([pscustomobject]@{ Relation = $relation; Mention = $mention; Start = $start; Things = $things; Object = $object; ObjectStart = $objectStart; Inverse = $inverse })
                }
            }
        }
        if ($candidates.Count -eq 0) { continue }

        # The longest name read; between readings of the same name, the plain one before its inverse
        $longest = ($candidates | Measure-Object -Property { $_.Mention.Length } -Maximum).Maximum
        $kept = @($candidates | Where-Object { $_.Mention.Length -eq $longest })
        $plainOnes = @($kept | Where-Object { -not $_.Inverse })
        if ($plainOnes.Count -gt 0) { $kept = $plainOnes }
        $reply = $null
        foreach ($candidate in $kept) {
            $said = Get-LambekFactReply -Candidate $candidate -Base $base -Facts $facts -Language $language -Words $words
            if (-not $said) { continue }
            # Two readings that say different things: it is not known which was asked
            if ($reply -and $reply.Reply -cne $said.Reply) { return $null }
            if (-not $reply) { $reply = $said }
        }
        if (-not $reply) { return $null }
        # (a first name said alone that names many: which one is asked, and nothing is read)
        # (the name as it was written: "Napoleon" with its accent)
        $writtenName = "$($reply.Candidate.Mention.Name)"
        foreach ($token in @("$Text" -split '[^\p{L}\p{N}]+' | Where-Object { $_ })) { if ([LambekFacts]::Plain($token) -ceq $writtenName) { $writtenName = $token; break } }
        # (a name is written as one: "chien" in "qui est un chien ?" names nobody the user told of, it asks of a kind)
        $writtenAsName = $writtenName -cmatch '^\p{Lu}'
        $writtenName = "$($writtenName.Substring(0, 1).ToUpperInvariant())$($writtenName.Substring(1))"
        if ($reply.PSObject.Properties['Which'] -and $reply.Which) {
            if (@((Get-LambekTold).ToArray() | Where-Object { " $([LambekFacts]::Plain("$($_.Text)")) ".Contains(" $($reply.Candidate.Mention.Name) ") }).Count -gt 0) {
                if (-not $facts['NotTold'] -or -not $writtenAsName) { return $null }
                return [pscustomobject]@{ Language = $language; Reply = ($facts['NotTold'] -f $writtenName); Fact = $null }
            }
            return [pscustomobject]@{ Language = $language; Reply = ($facts['Which'] -f $writtenName); Fact = $null }
        }

        # What the user told comes first. Told about the same fact in this conversation, it is said, then what Wikidata
        # says; told something else about the same name ("Minou est un chat"), the conversation answers, not Wikidata
        $name = $reply.Candidate.Mention.Name
        # (by the words of the fact itself: "est" says nothing of which fact)
        $cues = @($reply.Candidate.Relation['Cues'] | ForEach-Object { "$_" } | Where-Object { -not $fillers.Contains($_) })
        $toldName = @((Get-LambekTold).ToArray() | Where-Object { " $([LambekFacts]::Plain("$($_.Text)")) ".Contains(" $name ") })
        $toldSame = @($toldName | Where-Object {
                $plainTold = " $([LambekFacts]::Plain("$($_.Text)")) "
                @($cues | Where-Object { $plainTold.Contains(" $_ ") }).Count -gt 0
            })
        if ($toldName.Count -gt 0 -and $toldSame.Count -eq 0) {
            # (said so, and nothing guessed: "Tom est un chat", then "quand Tom est-il ne ?"; a word that is no name
            # leaves the conversation to answer)
            if (-not $facts['NotTold'] -or -not $writtenAsName) { return $null }
            return [pscustomobject]@{ Language = $language; Reply = ($facts['NotTold'] -f $writtenName); Fact = $null }
        }
        $lines = [System.Collections.Generic.List[string]]::new()
        foreach ($fact in $toldSame) { $lines.Add(($facts['Told'] -f "$($fact.Text)".Trim().TrimEnd('.'))) }
        $lines.Add($reply.Reply)

        # On the board, as read, with where it was read and the day of the data; "pourquoi ?" says it
        $entry = [pscustomobject]@{
            Text = $reply.Reply; Form = $reply.Reply; Language = $language; Core = $reply.Core; Told = $base.Day
            Source = 'wikidata'; Thing = $reply.Thing.Id; Property = $reply.Candidate.Relation['Property']
        }
        $reads = @()
        $mention = $reply.Candidate.Mention
        if ($mention.PSObject.Properties['Owner'] -and $mention.Owner) {
            # (the fact that made the name sure is read too, and said when asked why)
            $owner = [pscustomobject]@{ Relation = $mention.Relation; Mention = [pscustomobject]@{ Name = $mention.Name; Length = $mention.Length; Surname = $false }; Start = $reply.Candidate.Start; Things = @($mention.Things); Object = $null; Inverse = $false }
            $ownerSaid = Get-LambekFactReply -Candidate $owner -Base $base -Facts $facts -Language $language -Words $words
            if (-not $ownerSaid) { return $null }
            $ownerEntry = [pscustomobject]@{
                Text = $ownerSaid.Reply; Form = $ownerSaid.Reply; Language = $language; Core = $ownerSaid.Core; Told = $base.Day
                Source = 'wikidata'; Thing = $ownerSaid.Thing.Id; Property = $mention.Relation['Property']
            }
            [void] (Get-LambekBoard).Put($ownerEntry, 'read', 'wikidata', $base.Day, $ownerSaid.Core, $false, $null, $ownerSaid.Reply, [int[]] @())
            Add-LambekWorldRead -Core $ownerSaid.Core
            $reads += [pscustomobject]@{ Source = $facts['Source']; Day = $base.Day; Line = $ownerSaid.Bare; Id = $ownerSaid.Thing.Id }
        }
        [void] (Get-LambekBoard).Put($entry, 'read', 'wikidata', $base.Day, $reply.Core, $false, $null, $reply.Reply, [int[]] @())
        $reads += [pscustomobject]@{ Source = $facts['Source']; Day = $base.Day; Line = $reply.Bare; Id = $reply.Thing.Id }
        Set-LambekLastProof -Read $reads
        Add-LambekWorldRead -Core $reply.Core
        return [pscustomobject]@{ Language = $language; Reply = ($lines -join "`n"); Fact = $entry }
    }
    return $null
}
