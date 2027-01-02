function Get-LambekPlanReferent {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan
    )

    # The files each step is about, weighted as in Lappin and Leass (1994): recency 100, direct object 50,
    # head noun 80, not in an adverbial 50. A step before the last one is one turn older: its weight is halved
    # (a list asked with no folder, "montre les pdf", is about the files of the one folder Lambek was given)
    # (not the whole folder of the user, where nothing is changed: which folder is then asked)
    $given = @(if ($env:LAMBEK_ACCESS -ne 'open') { Get-LambekAccessFolder | Where-Object { $_.Path.TrimEnd('\', '/') -ne $HOME } })
    $steps = @($Plan.Steps | Where-Object { $_.Action -and $_.Parameters } | Where-Object {
            $_.Parameters.Contains('Path') -or $_.Parameters.Contains('Source') -or
            ($_.Status -eq 'Ready' -and @((Get-LambekAction -Id $_.Action).Action.Parameters | Where-Object { $_.Name -eq 'Path' }).Count -gt 0)
        })
    $weight = 100 + 50 + 80 + 50
    for ($i = 0; $i -lt $steps.Count; $i++) {
        $parameters = [ordered]@{}
        if ($given.Count -eq 1 -and -not ($steps[$i].Parameters.Contains('Path') -or $steps[$i].Parameters.Contains('Source'))) { $parameters['Path'] = $given[0].Path }
        foreach ($key in $steps[$i].Parameters.Keys) {
            if ($key -notin 'Destination', 'NewName', 'Parent') { $parameters[$key] = $steps[$i].Parameters[$key] }
        }
        # ("cherche le fichier cv": when one file alone is named so, it is that one)
        $loose = $false
        if ($parameters.Contains('Name') -and $parameters['Name'] -is [string] -and -not [IO.Path]::HasExtension($parameters['Name'])) {
            $definition = @((Get-LambekAction -Id $steps[$i].Action).Action.Parameters | Where-Object { $_.Name -eq 'Name' -and $_['Loose'] })
            if ($definition.Count -eq 1) {
                $loose = $true
                $one = @(Find-LambekNamed -Name $parameters['Name'] -Part:($definition[0].Loose -eq 'part'))
                if ($one.Count -eq 1) {
                    $loose = $false
                    $parameters['Path'] = Split-Path -Path $one[0] -Parent
                    $parameters['Name'] = Split-Path -Path $one[0] -Leaf
                }
            }
        }
        # One file ("le fichier rapport.pdf", "the newest one"), several, or not known ("le fichier cv": by a part of a name)
        $number = 'plural'
        if ($loose) { $number = 'any' }
        elseif ($parameters.Contains('Name') -or ($parameters.Contains('Count') -and [int] $parameters['Count'] -eq 1)) { $number = 'singular' }
        [pscustomobject]@{
            Number     = $number
            Parameters = $parameters
            Salience   = $weight / [math]::Pow(2, $steps.Count - 1 - $i)
            Step       = $steps[$i].Step
        }
    }
}
