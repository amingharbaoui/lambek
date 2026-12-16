function Test-LambekCondition {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [AllowEmptyString()]
        [string] $Condition,

        [Parameter(Mandatory)]
        [System.Collections.IDictionary] $Parameters
    )

    # "?Name", "!Name" and "?Name=value", as in the templates, one after the other: all must hold
    foreach ($part in @($Condition -split '\s+' | Where-Object { $_ })) {
        if ($part -notmatch '^(?<sign>[?!])(?<name>[A-Za-z]+)(?:=(?<value>[\w.-]+))?$') { return $false }
        $isSet = $Parameters.Contains($Matches['name'])
        if ($isSet -and $Matches['value']) { $isSet = [string] $Parameters[$Matches['name']] -eq $Matches['value'] }
        if ($Matches['sign'] -eq '?' -and -not $isSet) { return $false }
        if ($Matches['sign'] -eq '!' -and $isSet) { return $false }
    }
    return $true
}
