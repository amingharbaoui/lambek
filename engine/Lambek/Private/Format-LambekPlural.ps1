function Format-LambekPlural {
    param([string] $Template, [string] $Language, [object[]] $Values)

    # "{0} {0:fichier|fichiers}": the form each number asks for, then the values
    $numbers = [long[]] @($Values | ForEach-Object { if ($_ -is [int] -or $_ -is [long] -or $_ -is [double]) { [long] $_ } else { 2 } })
    return [LambekSpeech]::Plural($Template, $Language, $numbers) -f $Values
}
