function Test-LambekMcpArgument {
    param(
        [System.Collections.IDictionary] $Schema,
        [System.Collections.IDictionary] $Arguments
    )

    $properties = @{}
    if ($Schema.Contains('properties')) { $properties = $Schema.properties }

    if ($Schema.Contains('required')) {
        foreach ($name in $Schema.required) {
            if (-not $Arguments.Contains($name)) { New-LambekMcpViolation "$name is required." }
        }
    }
    if ($Schema.Contains('additionalProperties') -and $Schema.additionalProperties -eq $false) {
        foreach ($name in $Arguments.Keys) {
            if (-not $properties.Contains($name)) { New-LambekMcpViolation "$name is not a parameter of this tool." }
        }
    }

    foreach ($name in $Arguments.Keys) {
        if (-not $properties.Contains($name)) { continue }
        $rules = $properties[$name]
        $value = $Arguments[$name]

        if ($rules.Contains('enum') -and $value -notin @($rules.enum)) {
            New-LambekMcpViolation "$name must be one of: $(@($rules.enum) -join ', ')."
        }
        if ($rules.Contains('const') -and $value -ne $rules.const) {
            New-LambekMcpViolation "$name must be $($rules.const)."
        }
        if ($value -is [string]) {
            if ($rules.Contains('minLength') -and $value.Length -lt $rules.minLength) { New-LambekMcpViolation "$name is too short." }
            if ($rules.Contains('maxLength') -and $value.Length -gt $rules.maxLength) { New-LambekMcpViolation "$name is too long." }
            if ($rules.Contains('pattern') -and $value -cnotmatch $rules.pattern) { New-LambekMcpViolation "$name does not match $($rules.pattern)." }
        }
        if ($value -is [long] -or $value -is [double]) {
            if ($rules.Contains('minimum') -and $value -lt $rules.minimum) { New-LambekMcpViolation "$name must be at least $($rules.minimum)." }
            if ($rules.Contains('maximum') -and $value -gt $rules.maximum) { New-LambekMcpViolation "$name must be at most $($rules.maximum)." }
            if ($rules.Contains('exclusiveMinimum') -and $value -le $rules.exclusiveMinimum) { New-LambekMcpViolation "$name must be more than $($rules.exclusiveMinimum)." }
            if ($rules.Contains('exclusiveMaximum') -and $value -ge $rules.exclusiveMaximum) { New-LambekMcpViolation "$name must be less than $($rules.exclusiveMaximum)." }
        }
    }
}
