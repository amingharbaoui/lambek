function Test-LambekReading {
    param([string] $Text, [string] $Original, [string] $Language)

    # A reading and its defects: the types left once the words cancel (none for a sentence), and the words it cannot place.
    # A word it cannot place counts two, the smallest type that could let it vanish (x^r x)
    $request = Read-LambekRequest -Text (Repair-LambekPhrase -Text $Text) -Original $Original -Language $Language
    $grammar = Resolve-LambekGrammar -Request $request
    return [pscustomobject]@{
        Text    = $Text
        Request = $request
        Grammar = $grammar
        Defects = $grammar.Distance + 2 * $grammar.Unknown.Count
    }
}
