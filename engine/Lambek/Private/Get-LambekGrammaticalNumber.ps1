function Get-LambekGrammaticalNumber {
    param(
        [pscustomobject] $Request,

        # Only these nouns count ("image", "file"), when given
        [string[]] $Only
    )

    # Singular or plural, from the nouns of the request ("file" or "files", "fichier" or "fichiers")
    $nouns = @(Get-LambekGrammarLexicon -Language $Request.Language).Words
    $number = 'unknown'
    # The words that open the set a file is chosen from, as the packs give them ("among", "parmi")
    $among = @(foreach ($pack in $script:Packs.Values) { foreach ($action in $pack.Actions) { if ($action.ContainsKey('Which') -and $action.Which.ContainsKey('Among')) { $action.Which.Among } } }) | Select-Object -Unique
    for ($i = 0; $i -lt $Request.Words.Count; $i++) {
        $word = $Request.Words[$i]
        if ($word -match '^_' -or -not $nouns.ContainsKey($word) -or @($nouns[$word]) -notcontains 'o') { continue }
        if ($Only -and $word -notin $Only) { continue }
        # "parmi les images", "among the images": the files it is chosen from, not the file itself
        $before = @($Request.Tokens[[math]::Max(0, $i - 2)..[math]::Max(0, $i - 1)])
        if ($i -gt 0 -and @($before | Where-Object { $_ -in $among }).Count -gt 0) { continue }
        # A word the repair chose ("fils" read as "file") says nothing sure about the number
        if ($Only -and $Request.Tokens[$i] -in @($Request.Corrections | ForEach-Object { $_.To })) { continue }
        if ($Request.Tokens[$i] -ne $word) { return 'plural' }
        $number = 'singular'
    }
    return $number
}
