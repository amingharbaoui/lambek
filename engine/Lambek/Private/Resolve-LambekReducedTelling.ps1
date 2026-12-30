function Resolve-LambekReducedTelling {
    # A fact of the world told in words no other reader has ("Zorg a realise le film Blip"): what it says is kept as it
    # was said, and the questions about it are answered from it
    param([Parameter(Mandatory)] [string] $Text, [Parameter(Mandatory)] [string] $Language)

    $say = (Get-LambekLexicon -Language $Language).Dialogue
    $noted = $(if ($say -and $say['Say']) { $say['Say']['Noted'] })
    if (-not $noted) { return $null }
    $fact = Read-LambekWorldTold -Text $Text -Language $Language -World ([LambekWorld]::new($null, [string[]] @()))
    if (-not $fact) { return $null }
    $sentence = $Text.Trim().TrimEnd('.', '!', ' ')
    $core = "world($($fact -join '|'))"
    $statement = [pscustomobject]@{
        Action = 'verb:world'; Parameters = [ordered]@{}; What = $sentence; Agent = 'other'; Name = $fact[0]; Wish = $false; Time = $null; Day = $null
        Told = $null; Text = $sentence; Said = $null; Language = $Language; Hash = $null; Negated = $false; Core = "$core|"; Form = "told($core)"
    }
    return [pscustomobject]@{ Language = $Language; Reply = ($noted -f "$sentence."); Statement = $statement }
}
