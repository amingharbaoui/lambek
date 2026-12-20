function Get-LambekLogicWord {
    # The words of logic of a language, learned (tools/Learn-LambekLogicWords.ps1, Data/Forms/<language>.logic): what
    # each says of how many things ("all", "some", "no"), a word learned with two kinds saying neither; and its copulas,
    # the verbs that only join ("etre", "be"); the article a negation puts before what is done to, and the first letters
    # before which it is cut ("pas de poils", "pas d'ailes"); the words that say not, those that ask which one, those
    # that say a doubt and those that leave something out, as
    # Lambek writes a word ("nao", "n"; one written as two, "nient'altro", is left out). Nothing when the language has none
    param([string] $Language)

    if ($null -eq $script:LogicWords) { $script:LogicWords = @{} }
    if ($script:LogicWords.ContainsKey($Language)) { return $script:LogicWords[$Language] }
    $found = $null
    $path = Join-Path $PSScriptRoot "../Data/Forms/$Language.logic"
    if (Test-Path -LiteralPath $path -PathType Leaf) {
        $words = [System.Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)
        $twice = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $copulas = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $negated = $null
        $elided = [System.Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)
        $denials = [System.Collections.Generic.SortedSet[string]]::new([StringComparer]::Ordinal)
        $askers = [System.Collections.Generic.SortedSet[string]]::new([StringComparer]::Ordinal)
        $doubts = [System.Collections.Generic.SortedSet[string]]::new([StringComparer]::Ordinal)
        $exceptions = [System.Collections.Generic.SortedSet[string]]::new([StringComparer]::Ordinal)
        foreach ($word in [LambekLogicWords]::Read([IO.Path]::GetFullPath($path))) {
            if ($word.Kind -eq 'copula') { [void] $copulas.Add($word.Word); continue }
            if ($word.Kind -eq 'negated') { $negated = $word.Word; continue }
            if ($word.Kind -eq 'elided') { $cut = $word.Word -split ' ', 2; $elided[$cut[1]] = $cut[0]; continue }
            if ($word.Kind -in 'not', 'which') {
                $written = ConvertTo-LambekNormalizedText -Text $word.Word
                if ($written -notmatch '^[\p{L}\p{N}]+$') { continue }
                if ($word.Kind -eq 'not') { [void] $denials.Add($written) } else { [void] $askers.Add($written) }
                continue
            }
            # (a doubt or what leaves out may be written in up to three words or with a dash: "a lo mejor", "peut-etre")
            if ($word.Kind -in 'doubt', 'except') {
                $written = ConvertTo-LambekNormalizedText -Text $word.Word
                if ($written -notmatch '^[\p{L}\p{N}]+(?:[ -][\p{L}\p{N}]+){0,2}$') { continue }
                if ($word.Kind -eq 'doubt') { [void] $doubts.Add($written) } else { [void] $exceptions.Add($written) }
                continue
            }
            if ($words.ContainsKey($word.Word) -and $words[$word.Word] -ne $word.Kind) { [void] $twice.Add($word.Word) }
            $words[$word.Word] = $word.Kind
        }
        foreach ($word in $twice) { [void] $words.Remove($word) }
        if ($copulas.Count -gt 0) { $found = [pscustomobject]@{ Kinds = $words; Copulas = $copulas; Negated = $negated; Elided = $elided; Denials = [string[]] @($denials); Askers = [string[]] @($askers); Doubts = [string[]] @($doubts); Exceptions = [string[]] @($exceptions) } }
    }
    $script:LogicWords[$Language] = $found
    return $found
}
