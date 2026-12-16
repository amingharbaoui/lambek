function Get-LambekLanguageBelief {
    [CmdletBinding()]
    param(
        # The belief after the turns before (language -> probability), or nothing for a new chat
        [hashtable] $Belief,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]] $Tokens,

        # The text as it was typed (its accents tell languages apart)
        [string] $Text
    )

    # A hidden Markov model over the languages of a chat, filtered forward one turn at a time: the user mostly stays
    # in a language (0.9), and each word known in one language only is evidence for it (a word of another language
    # is ten times less likely). "ok" or a path says nothing, so the chat keeps its language; a full sentence in
    # another language moves it at once
    $languages = @(Get-LambekAvailableLanguage)
    $count = $languages.Count
    $stay = 0.9
    $switch = (1 - $stay) / [math]::Max(1, $count - 1)
    $prior = @{}
    foreach ($language in $languages) {
        $prior[$language] = 1.0 / $count
        if ($Belief) {
            $prior[$language] = 0.0
            foreach ($from in $languages) {
                $mass = 0.0
                if ($Belief.ContainsKey($from)) { $mass = [double] $Belief[$from] }
                $prior[$language] += $mass * $(if ($from -eq $language) { $stay } else { $switch })
            }
        }
    }
    $scores = Get-LambekLanguageScore -Tokens $Tokens -Text $Text -Forms
    $best = ($scores.Values | Measure-Object -Maximum).Maximum
    $posterior = @{}
    $total = 0.0
    foreach ($language in $languages) {
        # Likelihood ratio 10 per point of score behind the best language (in logs, to stay exact enough)
        $posterior[$language] = $prior[$language] * [math]::Pow(10, $scores[$language] - $best)
        $total += $posterior[$language]
    }
    foreach ($language in $languages) { $posterior[$language] = $posterior[$language] / $total }
    return $posterior
}
