function Repair-LambekRequest {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Text,

        [Parameter(Mandatory)]
        [string] $Original,

        [string] $Language = 'auto'
    )

    # The reading as typed
    $current = Test-LambekReading -Text $Text -Original $Original -Language $Language
    $corrections = [System.Collections.Generic.List[object]]::new()

    # A turn of phrase the user taught by saying it another way is read as that other way, with the values of now.
    # The grammar is the judge here too: it is kept only when the sentence explains more, and no value is lost
    $taught = Get-LambekFormReading -Request $current.Request
    if ($taught -and $taught -cne $current.Text) {
        $reading = Test-LambekReading -Text $taught -Original $Original -Language $Language
        if ($reading.Grammar.IsSentence -and $reading.Defects -lt $current.Defects -and (Test-LambekSameEntity -Before $current.Request -After $reading.Request)) {
            $corrections.Add([pscustomobject]@{ From = $Original; To = $taught; Distance = 0.0; Sense = 'form' })
            $current = $reading
        }
    }

    # Each word the grammar cannot place is tried against its closest known words, left to right.
    # The grammar is the judge: a correction is kept only when the sentence explains more with it,
    # the cheapest typing slip first. Paths, names and numbers never change.
    $done = [System.Collections.Generic.HashSet[string]]::new()
    # (a word of the language is no slip unless the message names a folder, a file or an extension, or the router reads
    # it as an order: "Rex is slow" is told, and never becomes "Rex is show", an order to list files; "a mae dele" never
    # "a mae del", an order to delete; "delet the fils in C:\Temp" still means files)
    $named = @($current.Request.Entities | Where-Object { $_.Type -in 'path', 'filename', 'called', 'extension' }).Count -gt 0
    $route = $null
    $routed = $false
    foreach ($token in @(Get-LambekUnplacedToken -Reading $current)) {
        if (-not $done.Add($token)) { continue }
        # (and a word of the language is changed only for a sentence then whole: "change the name of report.txt to
        # summary.txt" never becomes "change the make of...", an order to create; "delet the fils in C:\Temp" becomes
        # "delete the files in C:\Temp")
        $known = $current.Request.Language -and $current.Request.Language -ne 'auto' -and (Test-LambekKnownWord -Word $token.ToLowerInvariant() -Languages @($current.Request.Language))
        if ($known -and -not $named) {
            if (-not $routed) { $route = Get-LambekRoute -Text $Original -Language $current.Request.Language; $routed = $true }
            if (-not ($route -and $route.Act -eq 'Order')) { continue }
        }

        $best = $current
        $bestCost = 0.0
        $bestWord = $null
        foreach ($candidate in Get-LambekSpellingCandidate -Token $token -Language $current.Request.Language -Original $Original) {
            $changed = Get-LambekCorrectedText -Text $current.Text -Word $token -With $candidate.Word
            if ($changed -ceq $current.Text) { continue }

            $reading = Test-LambekReading -Text $changed -Original $Original -Language $Language
            if (-not (Test-LambekSameEntity -Before $current.Request -After $reading.Request)) { continue }
            if ($known -and -not $reading.Grammar.IsSentence) { continue }

            # Candidates come cheapest first, so fewer defects is the only way to win
            if ($reading.Defects -lt $best.Defects) {
                $best = $reading
                $bestCost = $candidate.Cost
                $bestWord = $candidate.Word
            }
        }

        if ($best -ne $current) {
            $corrections.Add([pscustomobject]@{ From = $token; To = $bestWord; Distance = $bestCost })
            $current = $best
        }
    }

    # A word still unknown may be a word of the dictionary: a synonym of a word Lambek knows, a meaning just above
    # or just below one ("relocate" is a way to "move"), or a phrase ("get rid of"). The grammar judges again
    $proposals = [System.Collections.Generic.List[object]]::new()
    $current = Repair-LambekFromDictionary -Current $current -Original $Original -Language $Language -Corrections $corrections -Proposals $proposals

    # A word still unknown may be read from what it looks like, when the sentence is whole with that reading:
    # a word of manner ("rapidement", "quickly") changes no file, a word an extension shortens ("zippes": .zip) names one
    foreach ($token in @(Get-LambekUnplacedToken -Reading $current)) {
        foreach ($sense in @(Get-LambekWordSense -Token $token -Language $current.Request.Language)) {
            # (a word written with a capital and small letters is a name, no extension shortened: "quel age a Tarzanix ?"
            # lists no .tar)
            if ($sense.Sense -eq 'abbreviation') {
                $written = [regex]::Match($Original, '(?<![\p{L}\p{N}])' + [regex]::Escape($token) + '(?![\p{L}\p{N}])', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
                if ($written.Success -and $written.Value -cmatch '^\p{Lu}\p{Ll}') { continue }
                # (nor in a message the router of acts reads as no order, a question above all: an extension guessed
                # must never make an action of "quel age a tarzanix ?")
                $route = Get-LambekRoute -Text $Original -Language $current.Request.Language
                if ($route -and $route.Act -and $route.Act -notin 'Order', 'Open') { continue }
                # (and only where the sentence names a place: the first letters of a word are no file type without
                # other sign of files, "ma liste de tarefas", "a reuniao as tres da tarde" in any language)
                if (@($current.Request.Entities | Where-Object Type -EQ 'path').Count -eq 0) { continue }
            }
            $changed = Get-LambekCorrectedText -Text $current.Text -Word $token -With $sense.With
            if ($changed -ceq $current.Text) { continue }
            $reading = Test-LambekReading -Text $changed -Original $Original -Language $Language
            if (-not $reading.Grammar.IsSentence -or $reading.Defects -ge $current.Defects) { continue }
            if (-not (Test-LambekSameEntity -Before $current.Request -After $reading.Request)) { continue }
            $corrections.Add([pscustomobject]@{ From = $token; To = $sense.With.Trim(); Distance = 0.0; Sense = $sense.Sense })
            $current = $reading
            break
        }
    }

    $request = $current.Request
    $request.Corrections = $corrections.ToArray()
    $proposal = $null
    if ($proposals.Count -gt 0 -and @(Get-LambekUnplacedToken -Reading $current | Where-Object { $_ -in $proposals[0].Word.Split(' ') }).Count -gt 0) { $proposal = $proposals[0] }
    $request | Add-Member -NotePropertyName Proposal -NotePropertyValue $proposal -Force
    $request | Add-Member -NotePropertyName Grammar -NotePropertyValue $current.Grammar -Force
    return $request
}
