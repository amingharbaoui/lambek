function Get-LambekProblemHolder {
    param([string] $Written, [string] $Language, [switch] $Speaker, [switch] $Listener)

    # Who has: "je" and "moi" are the one who speaks (said to Lambek: "vous", "you"), "ma soeur" and "votre soeur"
    # are the same one whatever side they are said from; "ils", "nous" are everyone in the problem
    $general = (Get-LambekLexicon -Language $Language).Dialogue['General']
    $problems = (Get-LambekLexicon -Language $Language).Dialogue['Problems']
    $plain = (ConvertTo-LambekNormalizedText -Text $Written).Trim()
    $me = @($general['Me']) + @($general['Speakers'] | Where-Object { $_ -notin @($problems['All']) })
    if ($Listener) { $me = @($general['Addressee']) }
    if ($Speaker -or $plain -in $me) { return [pscustomobject]@{ Key = 'speaker'; Written = $Written } }
    if ($plain -in @($problems['All'])) { return [pscustomobject]@{ Key = 'all'; Written = $Written } }
    # (an article says nothing of who it is: "le fils" and "son fils" are the same one; "mon" and "ma" say whose)
    $owners = @($general['Owners'])
    $articles = @($general['Determiners'] | Where-Object { $_ -notin $owners })
    $words = @($plain -split '[^\p{L}\p{N}]+' | Where-Object { $_ -and $_ -notin $articles } | ForEach-Object { if ($_ -in $owners) { '@' } else { $_ } })
    if ($words.Count -eq 0) { return $null }
    return [pscustomobject]@{ Key = "other:$($words -join ' ')"; Written = $Written }
}
