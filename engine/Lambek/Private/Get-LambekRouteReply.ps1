function Get-LambekRouteReply {
    # When the readers understood nothing they can act on, what the act of the message lets Lambek say instead of
    # "I did not understand": that it cannot do that yet (Open), has no hold on it (Elsewhere), thanks for being told how
    # the user feels (Feeling), or reads it only in French and English for now (Foreign). The key of the answer to say,
    # or nothing: the readers keep the last word whenever they read something
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [pscustomobject] $Route,

        [Parameter(Mandatory)]
        [pscustomobject] $Plan,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text
    )

    # The router abstained, or files are named: what is asked is for the packs, which ask what they miss
    if (-not $Route -or -not $Route.Act -or $Route.Files) { return $null }
    $steps = @($Plan.Steps)
    if ($steps.Count -eq 0) { return $null }
    # An action chosen (even one still missing a detail), or something told or asked whose meaning was read: the
    # readers said what it is. (A sentence they only took for a question or for "something else", with nothing read
    # in it, is not understood)
    if (@($steps | Where-Object { $_.Status -eq 'Ready' -or ($_.PSObject.Properties['Action'] -and $_.Action) }).Count -gt 0) { return $null }
    $read = @($steps | Where-Object {
            ($_.PSObject.Properties['Statement'] -and $_.Statement) -or ($_.PSObject.Properties['Asked'] -and $_.Asked) -or ($_.PSObject.Properties['ActSay'] -and $_.ActSay)
        })
    if ($read.Count -gt 0) { return $null }
    $language = $steps[0].Language
    # Small talk has its own answers
    if (Get-LambekTalk -Text $Text -Language $language) { return $null }
    $lexicon = Get-LambekLexicon -Language $language
    $key = $null
    if ($Route.Act -in 'Open', 'Elsewhere', 'Feeling') { $key = $Route.Act }
    # (a question is never thanked for as a feeling told: "Qui etait le seul President a effectuer deux mandats non
    # consecutifs ?")
    # (nor is a wish for an action, which names it with a verb to do: "je veux ecouter du jazz", read by Test-LambekWish)
    # (nor a message the example nearest of all says no feeling of, outvoted by examples farther: the thanks would be
    # said on a guess, "je veux le statut sur la luminosite de mon ecran" for "je suis triste", "je suis decourage")
    # (nor a message that names a thing the packs act on, a word that is what one of their verbs takes and no small
    # word: "Lista solo directorios en el directorio actual" is no "solo" said of oneself)
    # (nor a message read as something other than what the packs take care of: an order said on things they do not
    # know, "passe a l'episode suivant")
    if ($key -eq 'Feeling' -and ("$Text".TrimEnd() -match '[?\uFF1F]$' -or (Test-LambekWish -Text $Text -Language $language) -or
            ($Route.PSObject.Properties['Nearest'] -and $Route.Nearest -ne 'Feeling') -or (Test-LambekNamesThing -Text $Text -Language $language) -or
            @($steps | Where-Object { $_.PSObject.Properties['Act'] -and $_.Act -eq 'Other' }).Count -gt 0)) { $key = $null }
    # A fact, a question, a why, a world imagined or a problem, in a language whose sentences Lambek does not read yet
    elseif ($Route.Act -in 'Tell', 'Ask', 'World', 'Why', 'Imagine', 'Problem' -and -not $lexicon.Dialogue) { $key = 'Foreign' }
    if (-not $key -or -not $lexicon.Answer -or -not $lexicon.Answer[$key]) { return $null }
    return $key
}
