function Resolve-LambekCountTold {
    param([object[]] $Items, [string] $Language)

    # Told: said back; what says at most so many is kept here, the rest as the reasoning on kinds keeps it, read again
    # with how many when asked
    $say = (Get-LambekLexicon -Language $Language).Dialogue.Say
    $facts = @(foreach ($entry in $Items) { ConvertTo-LambekCountFact -Sentence $entry.Sentence -Item $entry.Item -Language $Language })
    $shape = 'Noted'
    if (-not (Test-LambekKept -What 'Told')) { $shape += 'Here' }
    Set-LambekLastProof
    return [pscustomobject]@{ Language = $Language; Reply = ($say[$shape] -f (@($facts | ForEach-Object { Format-LambekFact -Fact $_ -Language $Language -Register 'vous' }) -join ' ')); Facts = $facts }
}
