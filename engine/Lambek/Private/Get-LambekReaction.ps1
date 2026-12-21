function Get-LambekReaction {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        # The emoji the user reacted with to an answer
        [Parameter(Mandatory)]
        [string] $Emoji,

        [Parameter(Mandatory)]
        [string] $Language
    )

    # A reaction is read as the words Unicode CLDR gives its emoji in the language (Data/Forms/<language>.emoji, made by
    # tools/Learn-LambekEmoji.ps1), with what Lambek already knows of words: a word of thanks ("merci" for the folded
    # hands), a word of agreement ("d'accord", "super" for the thumb up), a word that denies ("non" for the thumb down).
    # Nothing is written for an emoji. A reaction is never an order: a thumb up under a plan does not run it, it is only
    # read. Nothing is learned from it either
    $table = Get-LambekEmojiTable -Language $Language
    if ($table.Count -le 1 -and $Language -ne 'en') {
        $Language = 'en'
        $table = Get-LambekEmojiTable -Language $Language
    }
    # (the same emoji in any skin tone, with or without the mark that asks for its colored form)
    $plain = ($Emoji.Trim() -replace '\uD83C[\uDFFB-\uDFFF]', '' -replace '\uFE0F', '')
    $entry = $table[$plain]
    if (-not $entry) { $entry = $table["$plain$([char] 0xFE0F)"] }

    $lexicon = Get-LambekLexicon -Language $Language
    $say = $lexicon.Dialogue.Say
    if (-not $say -or -not $say['ReactionUnknown']) { $say = (Get-LambekLexicon -Language 'en').Dialogue.Say }

    $act = 'unknown'
    $thanks = ''
    if ($entry) {
        $plainOf = { param($text) ((ConvertTo-LambekNormalizedText -Text "$text") -replace '[^\p{L}\p{N}\s]', ' ' -replace '\s+', ' ').Trim() }
        $words = @(@($entry.Label) + @($entry.Tags) | ForEach-Object { & $plainOf $_ } | Where-Object { $_ })
        $kinds = @{}
        foreach ($name in @($lexicon.Talk.Keys)) {
            foreach ($phrase in @($lexicon.Talk[$name].Phrases)) {
                $said = & $plainOf ($phrase -join ' ')
                if ($said -and $words -contains $said) {
                    $kinds[$name] = $true
                    if ($name -eq 'Thanks' -and -not $thanks) { $thanks = $said }
                }
            }
        }
        # (and the word of the language for yes, as its answers say it: "yes", "oui")
        $yes = $(if ($lexicon.PSObject.Properties['Facts'] -and $lexicon.Facts -and $lexicon.Facts.Yes) { & $plainOf $lexicon.Facts.Yes } else { '' })
        if ($yes -and $words -contains $yes) { $kinds['Okay'] = $true }
        $tokens = @($words | ForEach-Object { $_ -split ' ' } | Where-Object { $_ } | Select-Object -Unique)
        $denies = @($tokens | Where-Object { $_ -in @($lexicon.Negations) }).Count -gt 0
        # (or the contrary of a word of agreement, as the learned contraries say it: "schlecht" for the thumb down in
        # German, whose contrary "gut" agrees)
        if (-not $denies -and $lexicon.Talk.Contains('Okay')) {
            $agreeing = @($lexicon.Talk['Okay'].Phrases | Where-Object { @($_).Count -eq 1 } | ForEach-Object { & $plainOf (@($_)[0]) })
            $contraries = (Get-LambekAntonym -Language $Language).All
            $denies = @($tokens | Where-Object { $contraries.ContainsKey($_) -and @($contraries[$_] | Where-Object { (& $plainOf $_) -in $agreeing }).Count -gt 0 }).Count -gt 0
        }
        # (what denies first: the thumb down is no thanks even if one of its words is kind; then thanks, then agreement)
        if ($denies) { $act = 'disagree' }
        elseif ($kinds['Thanks']) { $act = 'thanks' }
        elseif ($kinds['Okay']) { $act = 'agree' }
    }

    $answer = switch ($act) {
        'disagree' { $say['ReactionWrong'] }
        'thanks' { Get-LambekTalk -Text $thanks -Language $Language -Vary }
        # (agreement needs no answer: the reaction is shown under the answer)
        'agree' { '' }
        default { $say['ReactionUnknown'] -f $Emoji.Trim() }
    }
    [pscustomobject]@{ Act = $act; Answer = "$answer"; Words = $(if ($entry) { $entry.Label } else { '' }) }
}
