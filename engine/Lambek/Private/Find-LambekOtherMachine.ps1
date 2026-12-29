function Find-LambekOtherMachine {
    <#
    .SYNOPSIS
        Finds the words that put a request on another machine than this one, when they name no server of the
        inventory ("on a remote machine", "on another computer", "on WIN99"), and the request without them.
    .DESCRIPTION
        Nothing here is written for one language. The place is an adposition, then the words of its noun, as the forms of
        the language read them, and that noun is a word for a computer (Get-LambekMachineWord). It is another machine when
        it is said with an indefinite word ("a", "another", "all") or an adjective of being elsewhere ("the remote
        machine"), and this one with "this", "my", "the" or "local". A place that is any other thing said to be remote is
        one too ("in a remote folder"), and so is a name written as machines are named, letters then a number.
        Returns nothing when the request stays on this machine.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string] $Text
    )

    if ($Text -notmatch '\s') { return }
    $language = Get-LambekLanguage -Tokens @(Get-LambekLanguageToken -Text $Text) -Text $Text -Forms
    $model = $(if ($language) { Get-LambekFormModel -Language $language })
    if (-not $model) { return }
    $read = @($model.ReadText($Text))
    if ($read.Count -lt 3) { return }

    # Where each word stands in the text (a word taken out of another, "em" and "outro" of "noutro", stands nowhere)
    $ends = [int[]]::new($read.Count)
    $cursor = 0
    for ($i = 0; $i -lt $read.Count; $i++) {
        $form = "$($read[$i].Form)"
        $at = $(if ($form) { $Text.IndexOf($form, $cursor, [StringComparison]::OrdinalIgnoreCase) } else { -1 })
        if ($at -ge 0 -and $Text.Substring($cursor, $at - $cursor) -notmatch '\p{L}{3,}') { $cursor = $at + $form.Length }
        $ends[$i] = $cursor
    }

    $words = $null
    for ($i = 1; $i -lt $read.Count - 1; $i++) {
        if ($read[$i].Upos -ne 'ADP') { continue }
        $last = $i + 1
        $far = $false
        $next = "$($read[$last].Form)"
        if ($next -cmatch '^\p{Lu}[\p{Lu}-]*\p{Lu}-?\d+$' -and -not (Test-LambekKnownExtension -Extension ".$($next.ToLowerInvariant())")) { $far = $true }
        else {
            # The words of the noun: what comes before it, the noun, and the adjectives after it
            while ($last -lt $read.Count - 1 -and $read[$last].Upos -in 'DET', 'PRON', 'ADJ', 'NUM') { $last++ }
            if ($read[$last].Upos -ne 'NOUN' -or $last - $i -gt 4) { continue }
            $noun = $last
            while ($last -lt $read.Count - 1 -and $read[$last + 1].Upos -eq 'ADJ') { $last++ }
            if ($null -eq $words) { $words = Get-LambekMachineWord -Language $language }
            $said = { param($item, $set) $set.Contains([LambekDictionary]::Normalize("$($item.Form)")) -or $set.Contains([LambekDictionary]::Normalize("$($item.Lemma)")) }
            $machine = & $said $read[$noun] $words.Nouns
            $around = @(if ($last -gt $i + 1) { $read[($i + 1)..$last] | Where-Object { $_ -ne $read[$noun] } })
            if (@($around | Where-Object { & $said $_ $words.Near }).Count -gt 0) { continue }
            $far = @($around | Where-Object { & $said $_ $words.Remote }).Count -gt 0
            if ($machine -and -not $far) { $far = @($around | Where-Object { "$($_.Feats)" -match 'Definite=Ind|PronType=(Ind|Tot)' -or (& $said $_ $words.Other) }).Count -gt 0 }
        }
        if (-not $far) { continue }

        $start = $ends[$i - 1]
        $end = $ends[$last]
        if ($end -le $start) { continue }
        return [pscustomobject]@{
            Said     = $Text.Substring($start, $end - $start).Trim()
            Rest     = ($Text.Substring(0, $start).TrimEnd() + $Text.Substring($end)).Trim()
            Language = $language
        }
    }
}
