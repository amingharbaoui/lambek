function ConvertTo-LambekSpeech {
    [CmdletBinding()]
    param(
        # What was found: yes, no, or what is supposed (usualyes, usualno)
        [Parameter(Mandatory)]
        [ValidateSet('yes', 'no', 'usualyes', 'usualno')]
        [string] $Verdict,

        # What it is about, as Lambek says it: "Socrate est mortel", "vous etes mortel"
        [Parameter(Mandatory)]
        [string] $Conclusion,

        # What it rests on: the things told, each with how it was read
        [Parameter(Mandatory)]
        [object[]] $Premises,

        [Parameter(Mandatory)]
        [string] $Language,

        # The conversation, for not saying it the same way twice in a row (each chat has its own)
        [object] $Key,

        # Every way of saying it, with what the listener read and what each satellite measured
        [switch] $All
    )

    # Lambek says an answer in its own sentence, made from what it means: the conclusion, what it rests on in the
    # order of the reasoning (Socrate is a man, every man is mortal), and the ways the language has to tie them
    # ("donc", "car", "puisque", ":"), to say again someone already said ("c'est un homme", "il"), and to join.
    # Every way is built. Each is then read by a second Lambek that gets the text only, never the meaning: it must
    # read back exactly the same conclusion and the same reasons, nothing more, in one way only, and find again that
    # the conclusion follows from them. The ways it reads are weighed by satellites (how the language sounds, learned
    # from free corpora; brevity; the answer first; no name said twice), fused as Lambek fuses its scorers. When no
    # way is read right, nothing is returned: the answer is said as before, in lines
    $data = Get-LambekSpeechData -Language $Language
    if (-not $data -or $Premises.Count -lt 1 -or $Premises.Count -gt 3) { return $null }

    # What the listener must read: the conclusion and each reason, as Lambek says them, read as Lambek's own words
    $said = Read-LambekCategorySentence -Sentence (ConvertTo-LambekSpeechPlain -Text $Conclusion) -Language $Language -Listener -Strict
    if (-not $said) { return $null }
    # (inside an answer only a name keeps its capital: "Yes, you are mortal")
    $Conclusion = $Conclusion.Trim().TrimEnd('.')
    if (-not ($said.Individual -and "$($said.Individual.Key)".StartsWith('name:'))) { $Conclusion = $Conclusion.Substring(0, 1).ToLowerInvariant() + $Conclusion.Substring(1) }
    $reasons = [System.Collections.Generic.List[object]]::new()
    foreach ($premise in $Premises) {
        $text = (Format-LambekFact -Fact $premise.Fact -Language $Language -Register 'vous' -Bare).Trim().TrimEnd('.').Trim()
        $item = Read-LambekCategorySentence -Sentence (ConvertTo-LambekSpeechPlain -Text $text) -Language $Language -Listener
        if (-not $item) { return $null }
        # (a sentence starts with a capital; inside an answer only a name keeps it)
        if (-not ($item.Individual -and "$($item.Individual.Key)".StartsWith('name:'))) { $text = $text.Substring(0, 1).ToLowerInvariant() + $text.Substring(1) }
        $reasons.Add([pscustomobject]@{ Text = $text; Item = $item })
    }
    # (what was told as it is asked is no reason to give: "Tweety ne vole pas : Tweety ne vole pas")
    $signature = Get-LambekCategorySignature -Item $said
    if (@($reasons | Where-Object { (Get-LambekCategorySignature -Item $_.Item) -ceq $signature }).Count -gt 0) { return $null }
    $ordered = @(Get-LambekSpeechOrder -Reasons $reasons.ToArray() -Conclusion $said)
    $meaning = [pscustomobject]@{
        Verdict    = $Verdict
        Conclusion = Get-LambekCategorySignature -Item $said
        Reasons    = (@($ordered | ForEach-Object { Get-LambekCategorySignature -Item $_.Item } | Sort-Object) -join "`n")
    }

    # (a part said the same way in many ways of saying it is read once)
    $script:SpeechReadings = @{}
    $candidates = @(Get-LambekSpeechCandidate -Verdict $Verdict -Conclusion ([pscustomobject]@{ Text = $Conclusion; Item = $said }) -Reasons $ordered -Language $Language)
    if ($candidates.Count -eq 0) { return $null }
    Measure-LambekSpeech -Candidates $candidates -Language $Language
    $check = {
        param($candidate)
        if (-not $candidate.PSObject.Properties['Right']) {
            $heard = Read-LambekSpeech -Text $candidate.Text -Language $Language
            $right = $null -ne $heard -and $heard.Verdict -eq $meaning.Verdict -and $heard.Conclusion -ceq $meaning.Conclusion -and $heard.Reasons -ceq $meaning.Reasons -and $heard.Follows
            $candidate | Add-Member -NotePropertyName Heard -NotePropertyValue $heard
            $candidate | Add-Member -NotePropertyName Right -NotePropertyValue $right
        }
        return $candidate.Right
    }
    # (every way, read, when they are asked for: to fit the satellites on answers known to be the best)
    if ($All -or $null -ne $script:SpeechCapture) {
        foreach ($candidate in $candidates) { [void] (& $check $candidate) }
        if ($All) { return $candidates }
        $script:SpeechCapture.Add($candidates)
    }
    if ($null -eq $Key) { $Key = Get-LambekTold }
    $chosen = Select-LambekSpeech -Candidates $candidates -Language $Language -Key $Key -Check $check
    # Counted for the benchmark of free messages: how many answers are said in a sentence made from what they mean
    if ($chosen) { $script:SpeechSaid++ }
    return $chosen
}
