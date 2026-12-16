function Resolve-LambekExist {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Text
    )

    # How many there are of a thing, told and asked: "il y a 3 chats", "there are three cats", "es gibt 3 Katzen";
    # "combien y a-t-il de chats ?", "how many cats are there?", "wie viele Katzen gibt es?". Said with the words of
    # the language that say something is there (Dialogue.General.Exist, learned where English says "there is" and
    # "there are"), at the head of a sentence and before how many; asked with the words that ask how many. What is told
    # is kept as told; a new number told of the same thing takes the place of the last one, and it is said; what is
    # asked is answered with the number told and the sentence it was told in, or that it was not told. "Il y a" is never
    # read as someone who has ("Minou y a 3 chats")
    if ($Text -notmatch '\p{L}') { return $null }
    $detected = Get-LambekLanguage -Tokens @(Get-LambekLanguageToken -Text $Text) -Text $Text -Forms -Letters
    $languages = @(@($detected) + @(Get-LambekAvailableLanguage | Where-Object { $_ -ne $detected } | Sort-Object))
    foreach ($language in $languages) {
        $general = (Get-LambekLexicon -Language $language).Dialogue['General']
        $exists = @(Get-LambekExistWord -Language $language)
        if ($exists.Count -eq 0) { continue }
        # (one sentence, a question when it ends with its mark)
        $said = $Text.Trim()
        if ($said -match '[.!?;]\s+\S') { return $null }
        $sentence = [pscustomobject]@{ Original = $said; Text = $said.TrimEnd('.', '!', '?', ';').Trim(); Question = $said.EndsWith('?') }
        $tokens = [string[]] @(ConvertTo-LambekExistToken -Text $sentence.Text)
        if ($tokens.Count -lt 2) { continue }
        if ($sentence.Question) {
            $asked = Read-LambekExistQuestion -Tokens $tokens -Exists $exists -General $general
            if (-not $asked) { continue }
            return Get-LambekExistAnswer -Noun $asked -Language $language
        }
        $told = Read-LambekExistTold -Sentence $sentence -Tokens $tokens -Exists $exists -Language $language
        if (-not $told) { continue }
        return Add-LambekExistTold -Told $told -Sentence $sentence -Language $language
    }
    return $null
}
