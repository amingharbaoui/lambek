function Add-LambekFactAge {
    param([string] $Sentence, [pscustomobject] $Fact, [string] $Language)

    # What holds for a time is said with the day it was told, when that was another day: "Vous avez faim (dit le
    # 6 octobre 2026)." Lambek does not know whether it still holds, so it says when it was told, never that it stopped.
    # What a thing is ("Rex est un chien") and a general rule ("tous les chats aiment le lait") are said as they are:
    # what one is does not wear off (Avicenna's dhati, against the wasfi that holds while it is so)
    if (-not $Sentence -or -not ($Fact.PSObject.Properties['Told'] -and $Fact.Told)) { return $Sentence }
    $today = (Get-LambekNow).ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture)
    if ([string]::CompareOrdinal("$($Fact.Told)", $today) -ge 0) { return $Sentence }
    if (Test-LambekFactLasting -Fact $Fact) { return $Sentence }
    $lexicon = Get-LambekLexicon -Language $Language
    $day = $null
    if ($lexicon.Facts) { $day = Format-LambekFactDate -Value "$($Fact.Told)" -Precision '11' -Facts $lexicon.Facts }
    $said = $(if ($day -and $lexicon.Dialogue.Say['ToldOn']) { $lexicon.Dialogue.Say['ToldOn'] -f $day } else { " ($($Fact.Told))" })
    # (inside the sentence, before its last mark)
    $end = [regex]::Match($Sentence, '[.!?\u00bb"]*$')
    return $Sentence.Substring(0, $end.Index) + $said + $end.Value
}
