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
    if ($Route -and $Route.Proposed -and $Route.Proposed -ne 'Order') { return $false }
    if ($parameters.Contains('Kind') -and $parameters['Kind']) { return $true }
    foreach ($pack in $script:Packs.Values) {
        if (-not $pack.Words.ContainsKey($Step.Language)) { continue }
        $words = $pack.Words[$Step.Language]
        foreach ($token in $tokens) {
            if ($words.ContainsKey("$token") -and @($words["$token"] | Where-Object { $_ -eq 'o' }).Count -gt 0) { return $true }
        }
    }
    return $false
}
