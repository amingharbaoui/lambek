function Format-LambekFact {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Fact,

        [Parameter(Mandatory)]
        [string] $Language,

        [string] $Register = 'vous',

        # In a list that already says it was told ("parce que vous m'avez dit :", "deduit avec :"): what cannot be said
        # back is only quoted, "...", not "vous m'avez dit : ..." again
        [switch] $Bare,

        # In a line that already says the day it was told ("Dit le 6 octobre 2026. ..."): not said again
        [switch] $Undated
    )

    # One thing told, said back. First as a sentence, the user's own turned to the other side ("you bought a car"),
    # kept only when reading it again gives the same thing told; otherwise in the user's own words, quoted:
    # what Lambek cannot say right is never said in a form ("Who: ... What: ..."), nor guessed
    $lexicon = Get-LambekLexicon -Language $Language
    $say = $lexicon.Dialogue.Say
    # How many there are of a thing ("il y a 3 chats"): said back as it was said; nobody is in it to be turned to the
    # other side ("ci sono 3 gatti" is never "vi sono")
    if ("$($Fact.Action)" -eq 'verb:exist') {
        $said = "$($Fact.Text)".Trim().TrimEnd('.', '!', ';').Trim()
        return "$($said.Substring(0, 1).ToUpperInvariant())$($said.Substring(1))."
    }
    # One of several told in one sentence ("Rex et Max sont des chiens"): that sentence, as it was said, from the
    # other side
    if ($Fact.PSObject.Properties['Joined'] -and $Fact.Joined) {
        $whole = ConvertTo-LambekOtherSide -Text ("$($Fact.Joined)".Trim() -replace '[.!;]+$', '') -Language $Language -Register $Register
        if ($whole) {
            # (written the way each of them alone is: with a capital and a period, or without)
            $alone = $Fact.PSObject.Copy()
            $alone.PSObject.Properties.Remove('Joined')
            $plain = "$(Format-LambekFact -Fact $alone -Language $Language -Register $Register -Bare:$Bare -Undated:$Undated)".Trim()
            $whole = $whole.Trim().TrimEnd('.')
            # (or, when each alone is only quoted, as a sentence of its own)
            $sentence = $plain -match '^\p{L}'
            if (-not $sentence -or $plain -cmatch '^\p{Lu}') { $whole = $whole.Substring(0, 1).ToUpperInvariant() + $whole.Substring(1) }
            if (-not $sentence -or $plain.EndsWith('.')) { $whole += '.' }
            return $whole
        }
    }
    # A rule told ("s'il pleut, je prends le bus"): the condition and what holds then, each said back and read again,
    # in the language it was told in, as everything told is ("if it rains" is never "si it rains")
    if ($Fact.PSObject.Properties['Condition'] -and $Fact.Condition -and $say['IfThen']) {
        $told = $Language
        if ($Fact.PSObject.Properties['Language'] -and $Fact.Language -and $Fact.Language -ne $Language) {
            $own = Get-LambekLexicon -Language "$($Fact.Language)"
            if ($own.Dialogue -and $own.Dialogue.Say['IfThen']) { $told = "$($Fact.Language)"; $lexicon = $own }
        }
        $if = Get-LambekFactSentence -Fact $Fact.Condition -Register $Register
        $then = Get-LambekFactSentence -Fact $Fact -Register $Register
        if ($if -and $then) {
            $sentence = $lexicon.Dialogue.Say['IfThen'] -f (Format-LambekInline -Text $if -Language $told), (Format-LambekInline -Text $then -Language $told)
            $general = $lexicon.Dialogue['General']
            if ($general -and $general['Elide']) { foreach ($pair in $general['Elide'].GetEnumerator()) { $sentence = [regex]::Replace($sentence, "(?<!\p{L})$([regex]::Escape($pair.Key))(?!\p{L})", $pair.Value) } }
            $sentence = $sentence.Substring(0, 1).ToUpperInvariant() + $sentence.Substring(1)
            return "$sentence."
        }
        return $say[$(if ($Bare -and $say['Quote']) { 'Quote' } else { 'Quoted' })] -f ($say['IfThen'] -f "$($Fact.Condition.Text)".Trim(), "$($Fact.Text)".Trim())
    }
    if ($Fact.PSObject.Properties['Text'] -and $Fact.Text -and $Fact.Language) {
        $sentence = Get-LambekFactSentence -Fact $Fact -Register $Register
        if ($sentence) {
            # "yesterday" told another day is said with the day it was
            if ($Fact.PSObject.Properties['PreviousHash'] -and $Fact.Time -and $Fact.Day) { $sentence += " ($(Format-LambekDay -Day ([datetime] $Fact.Day) -Language $Language))" }
            if ($Undated) { return $sentence }
            return (Add-LambekFactAge -Sentence $sentence -Fact $Fact -Language $Language)
        }
        $quoted = $say[$(if ($Bare -and $say['Quote']) { 'Quote' } else { 'Quoted' })] -f "$($Fact.Text)".Trim()
        if ($Undated) { return $quoted }
        return (Add-LambekFactAge -Sentence $quoted -Fact $Fact -Language $Language)
    }
    # Without the words it was told in (a line of an older journal): what it was about, then what
    if ($Fact.PSObject.Properties['What'] -and $Fact.What) { $what = $Fact.What }
    else { $what = Get-LambekStepSentence -Step ([pscustomobject]@{ Action = $Fact.Action; Parameters = $Fact.Parameters; Output = $null }) -Language $Language -Units $lexicon.Answer.Units -Unchecked }
    # (in the middle of a sentence: "about you: delete the files...", not "Delete the files....")
    $what = "$what".Trim().TrimEnd('.')
    if ($what -cmatch '^\p{Lu}\p{Ll}') { $what = $what.Substring(0, 1).ToLowerInvariant() + $what.Substring(1) }
    $who = $say['Speaker']
    if ($Fact.Agent -ne 'speaker') { $who = $Fact.Name }
    $when = ''
    if ($Fact.Time) { $when = $say['When'] -f $Fact.Time }
    # "yesterday" told another day is said as the day it was
    if ($Fact.PSObject.Properties['PreviousHash'] -and $Fact.Day) { $when = $say['When'] -f (Format-LambekDay -Day ([datetime] $Fact.Day) -Language $Language) }
    $shape = 'Fact'
    if ($Fact.Wish) { $shape = 'FactWished' }
    return $say[$shape] -f $who, $what, $when
}
