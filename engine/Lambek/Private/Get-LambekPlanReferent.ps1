function Get-LambekPlanReferent {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan
    )

    # The files each step is about, weighted as in Lappin and Leass (1994): recency 100, direct object 50,
    # head noun 80, not in an adverbial 50. A step before the last one is one turn older: its weight is halved
    $steps = @($Plan.Steps | Where-Object { $_.Action -and $_.Parameters -and ($_.Parameters.Contains('Path') -or $_.Parameters.Contains('Source')) })
    $weight = 100 + 50 + 80 + 50
    for ($i = 0; $i -lt $steps.Count; $i++) {
        $parameters = [ordered]@{}
        foreach ($key in $steps[$i].Parameters.Keys) {
            if ($key -notin 'Destination', 'NewName', 'Parent') { $parameters[$key] = $steps[$i].Parameters[$key] }
        }
        # One file ("le fichier rapport.pdf", "the newest one") or several
        $number = 'plural'
        if ($parameters.Contains('Name') -or ($parameters.Contains('Count') -and [int] $parameters['Count'] -eq 1)) { $number = 'singular' }
        [pscustomobject]@{
            Number     = $number
            Parameters = $parameters
            Salience   = $weight / [math]::Pow(2, $steps.Count - 1 - $i)
            Step       = $steps[$i].Step
        }
    }
}
