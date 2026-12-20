function Test-LambekFileObject {
    param([pscustomobject] $Step, [pscustomobject] $Request, [pscustomobject] $Route)

    # An action of the files pack needs files to act on. A folder, a path, a file name, an extension or a pronoun for
    # files named before is enough;
    # else the message must read as an order (the router proposes no other act for it), and name files with a word of
    # the pack ("fichiers", "photos", "chansons") or a kind of file
    if (-not "$($Step.Action)".StartsWith('files.')) { return $true }
    $parameters = $Step.Parameters
    foreach ($name in 'Path', 'Source', 'Destination', 'Parent', 'Name', 'NewName', 'Extension', 'ExceptExtension', 'ExceptName') {
        if ($parameters.Contains($name) -and $parameters[$name]) { return $true }
    }
    # ("restaure-les": files named before, by a pronoun)
    $tokens = @($Request.Tokens) + @($Request.Words)
    # (a pronoun, not an article: joined to its verb, "restaure-les", or last, "show them")
    $pronouns = @((Get-LambekLexicon -Language $Step.Language).FollowUp['Pronouns'])
    $said = @($Request.Tokens)
    if ($said.Count -gt 0 -and $said[-1] -in $pronouns) { return $true }
    foreach ($pronoun in $pronouns) { if ("$($Request.Original)" -match "(?i)\p{L}-$([regex]::Escape($pronoun))(?!\p{L})") { return $true } }
    $named = $parameters.Contains('Kind') -and $parameters['Kind']
    $lemmas = $null
    foreach ($pack in $script:Packs.Values) {
        # (or the name of an extension a pack knows, as written or as its lemma: "logs" is files ".log")
        if (-not $named -and $pack.PSObject.Properties['Kinds'] -and $pack.Kinds -and $pack.Kinds.Count -gt 0) {
            if ($null -eq $lemmas) {
                $model = Get-LambekFormModel -Language $Step.Language
                $lemmas = @(if ($model) { $model.ReadText("$($Request.Original)") | ForEach-Object { "$($_.Lemma)".ToLowerInvariant() } }) + $tokens
            }
            foreach ($extensions in $pack.Kinds.Values) {
                if (@($extensions | Where-Object { "$_".TrimStart('.') -in $lemmas }).Count -gt 0) { $named = $true; break }
            }
        }
        if ($named -or -not $pack.Words.ContainsKey($Step.Language)) { continue }
        $words = $pack.Words[$Step.Language]
        foreach ($token in $tokens) {
            if ($words.ContainsKey("$token") -and @($words["$token"] | Where-Object { $_ -eq 'o' }).Count -gt 0) { $named = $true; break }
        }
    }
    # (one that names files so, and that the router hesitates to read as an order, the order second closer than its
    # margin, it reads as nothing else sure: "efface les vieux logs"; "please remove that event" names no files)
    $hesitates = $Route -and $Route.PSObject.Properties['Hesitates'] -and $Route.Hesitates -and $Route.Second -eq 'Order'
    if ($Route -and $Route.Proposed -and $Route.Proposed -ne 'Order' -and -not ($hesitates -and $named)) { return $false }
    return [bool] $named
}
