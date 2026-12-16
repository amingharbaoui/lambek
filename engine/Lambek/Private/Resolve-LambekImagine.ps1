function Resolve-LambekImagine {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Text
    )

    # "et si Tweety etait un pingouin ?": a world of its own, made of what was told and of what is imagined, where
    # Lambek reasons as everywhere else. What contradicts what is imagined is set aside, as little as can be (what was
    # said of one before rules about every one), and said. Then what would change is said in the conditional, or the
    # question asked with it is answered there ("..., est-ce qu'il volerait ?"). Nothing told is ever changed: the
    # world is only imagined, it is kept nowhere
    if ($Text -notmatch '\?\s*$') { return $null }
    $language = Get-LambekLanguage -Tokens @(Get-LambekLanguageToken -Text $Text)
    $words = Get-LambekCategoryVocabulary -Language $language
    if (-not $words -or -not $words.Data['Imagine']) { return $null }
    $imagine = $words.Data['Imagine']
    $plain = (($Text.Trim() -replace '\?\s*$', '') -replace '\s+', ' ').Trim()
    $rest = $null
    $bare = $false
    foreach ($word in @($imagine['Words']) | Sort-Object { -"$_".Length }) {
        if ($plain.StartsWith("$word", [System.StringComparison]::OrdinalIgnoreCase)) {
            $rest = $plain.Substring("$word".Length).Trim()
            # (a plain "si" may start a rule as well: only what reads as a world of rules about every one is taken then)
            $bare = "$word" -in @($imagine['Bare'])
            break
        }
    }
    if (-not $rest) { return $null }
    $comma = $rest.IndexOf(',')
    $supposed = $(if ($comma -ge 0) { $rest.Substring(0, $comma).Trim() } else { $rest })
    $asked = $(if ($comma -ge 0) { $rest.Substring($comma + 1).Trim() } else { '' })
    if ($supposed -notmatch "^[\p{L}'\u2019 -]+$") { return $null }

    $item = Read-LambekCategorySentence -Sentence $supposed -Language $language -Imagined
    if ($item -and -not "$($item.Kind)".StartsWith('ask')) {
        $reply = Resolve-LambekImagineCategory -Item $item -Supposed $supposed -Asked $asked -Language $language
        if ($reply) { return [pscustomobject]@{ Language = $language; Reply = $reply } }
    }
    if ($bare) { return $null }
    $reply = Resolve-LambekImagineRule -Supposed $supposed -Language $language
    if ($reply) { return [pscustomobject]@{ Language = $language; Reply = $reply } }
    return $null
}
