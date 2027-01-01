function Format-LambekPlural {
    param([string] $Template, [string] $Language, [object[]] $Values)

    # "{0} {0:fichier|fichiers}": the form each number asks for, then the values
    $numbers = [long[]] @($Values | ForEach-Object { if ($_ -is [int] -or $_ -is [long] -or $_ -is [double]) { [long] $_ } else { 2 } })
    # (a large number in groups, as its language writes it: "15 903", "15,903")
    $culture = [cultureinfo]::GetCultureInfo($Language)
    $shown = [object[]] @($Values | ForEach-Object { if (($_ -is [int] -or $_ -is [long]) -and [Math]::Abs([long] $_) -ge 10000) { ([long] $_).ToString('N0', $culture) } else { $_ } })
    return [LambekSpeech]::Plural($Template, $Language, $numbers) -f $shown
}
