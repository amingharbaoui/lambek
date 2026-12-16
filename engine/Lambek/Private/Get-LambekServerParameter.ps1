function Get-LambekServerParameter {
    # The parameters of a step on one server: those of the step, with the values said for that server alone in their
    # place ("on WIN01, C:\LambekLab" while the others keep /srv/lambek-lab)
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan,

        [Parameter(Mandatory)]
        [pscustomobject] $Step,

        [Parameter(Mandatory)]
        [string] $Server
    )

    $parameters = [ordered]@{}
    foreach ($key in $Step.Parameters.Keys) { $parameters[$key] = $Step.Parameters[$key] }
    # (first the folder Lambek took itself, the only one of that server; then what was said for that server)
    foreach ($table in 'AutoValues', 'ServerValues') {
        if (-not $Plan.PSObject.Properties[$table] -or -not $Plan.$table.Contains($Server)) { continue }
        $own = $Plan.$table[$Server]
        foreach ($key in @($own.Keys)) {
            $where = $key -split '\|', 2
            if ([int] $where[0] -eq $Step.Step) { $parameters[$where[1]] = $own[$key] }
        }
    }
    # (on a Windows server, a folder written with / is the same folder: C:/LambekLab is C:\LambekLab)
    $target = @($Plan.Targets | Where-Object { $_.Name -eq $Server })[0]
    if ($target -and $target.System -eq 'Windows' -and $Step.Action) {
        foreach ($parameter in (Get-LambekAction -Id $Step.Action).Action.Parameters) {
            $name = $parameter['Name']
            if (@($parameter['Entities']) -contains 'path' -and $parameters.Contains($name) -and ([string] $parameters[$name]) -match '^[A-Za-z]:/') {
                $parameters[$name] = ([string] $parameters[$name]).Replace('/', '\')
            }
        }
    }
    return $parameters
}
