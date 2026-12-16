function Get-LambekServerWord {
    # The words a language has for a server: the meaning of the English "server" that is a kind of computer (WordNet
    # 04224016-n, found by its place under "computer", never by its number), read in the language, with the English
    # words of that meaning, which several languages say as they are ("der Server", "il server")
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Language
    )

    if ($null -eq $script:ServerWords) { $script:ServerWords = @{} }
    if ($script:ServerWords.ContainsKey($Language)) { return , $script:ServerWords[$Language] }

    $words = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $english = Get-LambekDictionary -Language en
    $meanings = @(foreach ($synset in $english.Senses('server', 'en', 'n')) {
            if (Test-LambekKindOf -Dictionary $english -Synset $synset -Word 'computer') { $synset }
        })
    $own = $(if ($Language -eq 'en') { $english } else { Get-LambekDictionary -Language $Language })
    foreach ($synset in $meanings) {
        foreach ($word in @($english.Written($synset, 'en')) + @($own.Written($synset, $Language))) {
            # (a single word: "ordenador principal" is not said for a server)
            if ($word -and $word -notmatch '[_\s]') { [void] $words.Add([LambekDictionary]::Normalize($word)) }
        }
    }
    $script:ServerWords[$Language] = $words
    return , $words
}
