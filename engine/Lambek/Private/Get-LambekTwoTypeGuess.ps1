function Get-LambekTwoTypeGuess {
    param(
        [pscustomobject] $Request,
        [string[]] $Unknown
    )

    # Two words the grammar does not know ("zorglube les flurps dans C:\Temp"): one equation, two unknowns. The learned
    # forms say what each word is in this sentence (a verb, a noun), and a word may only take the types the words of
    # the lexicon with that part of speech take; every pair of such types that lets the sentence reduce to s is a
    # solution. The word that names an action is the one asked about; the other is said with it
    # Two unknowns need something to hold on to: a value the order is about ("C:\Temp", ".tmp"). Without one ("suprimer
    # fichers", "parles tu anglais"), the closest request or the small talk says it better than a guess
    if (@($Request.Entities).Count -eq 0) { return $null }
    $lexicon = Get-LambekGrammarLexicon -Language $Request.Language
    $byPart = Get-LambekPartType -Language $Request.Language
    $words = Get-LambekSentenceReading -Text "$($Request.Original)" -Language $Request.Language
    $candidates = @{}
    foreach ($word in $Unknown) {
        $token = $word
        for ($i = 0; $i -lt $Request.Words.Count; $i++) { if ($Request.Words[$i] -eq $word) { $token = $Request.Tokens[$i]; break } }
        $parts = @()
        if ($words) { $parts = @($words.Lemmas($token, $Request.Language) | ForEach-Object { $_.Pos } | Select-Object -Unique) }
        $types = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::Ordinal)
        foreach ($part in $parts) { if ($byPart.ContainsKey($part)) { foreach ($type in $byPart[$part]) { [void] $types.Add($type) } } }
        if ($types.Count -eq 0) { return $null }
        $candidates[$word] = [pscustomobject]@{ Token = $token; Types = [string[]] @($types) }
    }

    # The counts the known words can reach, then the pairs of types that complete one to s
    $reachable = [System.Collections.Generic.HashSet[string]]::new()
    [void] $reachable.Add('')
    foreach ($word in $Request.Words) {
        if (-not $lexicon.Words.ContainsKey($word)) { continue }
        $next = [System.Collections.Generic.HashSet[string]]::new()
        foreach ($count in $reachable) { foreach ($type in $lexicon.Words[$word]) { [void] $next.Add((Get-LambekTypeCountKey -Count $count -Type $type)) } }
        $reachable = $next
    }
    $first = $Unknown[0]
    $second = $Unknown[1]
    $times = @{}
    foreach ($word in $Unknown) { $times[$word] = @($Request.Words | Where-Object { $_ -eq $word }).Count }
    $solutions = [System.Collections.Generic.List[object]]::new()
    foreach ($one in $candidates[$first].Types) {
        foreach ($other in $candidates[$second].Types) {
            $count = ''
            for ($k = 0; $k -lt $times[$first]; $k++) { $count = Get-LambekTypeCountKey -Count $count -Type $one }
            for ($k = 0; $k -lt $times[$second]; $k++) { $count = Get-LambekTypeCountKey -Count $count -Type $other }
            $fits = $false
            foreach ($known in $reachable) { if ((Get-LambekTypeCountKey -Count $known -Type '' -Add $count) -eq 's:1') { $fits = $true; break } }
            if (-not $fits) { continue }
            $trial = Resolve-LambekGrammar -Request $Request -Hypothesis @{ $first = @($one); $second = @($other) } -SentenceOnly
            if ($trial.IsSentence) { $solutions.Add([pscustomobject]@{ $first = $one; $second = $other }) }
        }
    }
    if ($solutions.Count -eq 0) { return $null }

    # The word asked about: the one whose types name an action, the other said with what it is
    $action = { param($type) $type -match '(^|\s)s(\s|$)' }
    $asked = $first
    if (@($solutions | Where-Object { & $action $_.$second }).Count -gt @($solutions | Where-Object { & $action $_.$first }).Count) { $asked = $second }
    $with = @($Unknown | Where-Object { $_ -ne $asked })[0]
    $types = [string[]] @($solutions | ForEach-Object { $_.$asked } | Select-Object -Unique)
    return [pscustomobject]@{
        Word     = $asked
        Token    = $candidates[$asked].Token
        Language = $Request.Language
        Types    = $types
        IsAction = @($types | Where-Object { & $action $_ }).Count -gt 0
        Also     = [pscustomobject]@{ Word = $with; Token = $candidates[$with].Token; Types = [string[]] @($solutions | ForEach-Object { $_.$with } | Select-Object -Unique) }
    }
}
