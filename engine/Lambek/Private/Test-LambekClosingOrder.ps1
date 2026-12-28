function Test-LambekClosingOrder {
    # Whether a sentence is an order said as its thing and then the infinitive of its verb, as German and Dutch say it
    # ("den Dienst spooler starten", "de service spooler stoppen"): the verb of an action last, in a language that types
    # its orders so, and before it only small words, names and things of the packs. "They started" is read in the same
    # letters, so the forms of the words alone do not tell
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Request,

        # The reading of the sentence, when it is at hand
        [pscustomobject] $Grammar
    )

    $tokens = @($Request.Tokens)
    $words = @($Request.Words)
    $last = $tokens.Count - 1
    if ($last -lt 1 -or $words.Count -ne $tokens.Count -or $tokens[$last] -ne $words[$last] -or "$($Request.Original)".Trim() -match '\?$') { return $false }
    if (-not (Test-LambekActionVerb -Word $words[$last])) { return $false }
    if (-not $Grammar) { $Grammar = Resolve-LambekGrammar -Request $Request }
    $typed = @{}
    foreach ($item in @($Grammar.Assignment)) { $typed[[int] $item.Position] = "$($item.Type)" }
    if (-not $typed.ContainsKey($last) -or $typed[$last] -notmatch '^\w+\^r s$') { return $false }
    $small = Get-LambekLearnedSmallWord -Language $Request.Language
    for ($i = 0; $i -lt $last; $i++) {
        if (-not $small.Contains($tokens[$i]) -and $tokens[$i] -notmatch '^_[a-z]+_$' -and -not ($typed.ContainsKey($i) -and $typed[$i] -notmatch '(^|\s)s(\s|$)')) { return $false }
    }
    return $true
}
