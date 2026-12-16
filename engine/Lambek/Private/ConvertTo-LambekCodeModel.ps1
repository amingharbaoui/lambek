function ConvertTo-LambekCodeModel {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [PSTypeName('Lambek.Plan')]
        [pscustomobject] $Plan
    )

    # One operation per step, in the order the plan runs them
    $steps = [System.Collections.Generic.List[object]]::new()
    foreach ($number in $Plan.Order) {
        $steps.Add((ConvertTo-LambekCodeStep -Step $Plan.Steps[$number - 1]))
    }

    return [pscustomobject]@{
        PSTypeName = 'Lambek.CodeModel'
        Original   = [string] $Plan.Original
        Steps      = $steps.ToArray()
    }
}
