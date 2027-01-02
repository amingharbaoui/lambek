function ConvertTo-LambekMcpParameter {
    param(
        [string] $Property,
        [object] $Schema,
        [bool] $Required
    )

    if ($Schema -isnot [System.Collections.IDictionary]) { return $null }
    foreach ($keyword in '$ref', 'anyOf', 'oneOf', 'allOf') {
        if ($Schema.Contains($keyword)) { return $null }
    }

    $type = 'string'
    if ($Schema.Contains('type')) {
        $types = @($Schema.type | Where-Object { $_ -ne 'null' })
        if ($types.Count -ne 1) { return $null }
        $type = [string] $types[0]
    }
    if ($type -notin 'string', 'integer', 'number', 'boolean') { return $null }

    $parts = @(Split-LambekMcpName -Name $Property)
    if ($parts.Count -eq 0) { return $null }
    $name = ($parts | ForEach-Object { $_.Substring(0, 1).ToUpperInvariant() + $_.Substring(1) }) -join ''

    $definition = @{ Name = $name; After = $parts }
    if ($Schema.Contains('enum')) {
        $choices = @{}
        foreach ($value in $Schema.enum) { $choices[([string] $value).ToLowerInvariant()] = [string] $value }
        $definition.Words = $choices
    }
    elseif ($type -eq 'boolean') {
        $definition.Words = @{ $parts[-1] = 'true' }
    }
    elseif ($type -in 'integer', 'number') {
        $definition.Entities = @('number')
        $definition.Fallback = $true
    }
    else {
        $definition.Entities = @('quoted', 'path', 'filename', 'called', 'url', 'email')
        $definition.Fallback = $true
        $definition.Free = $true
    }

    if ($Required) {
        $label = $parts -join ' '
        $definition.Required = $true
        $definition.Question = @{ en = "What should $label be?"; fr = "Quelle valeur pour $label ?" }
    }

    return [pscustomobject]@{
        Name       = $name
        Property   = $Property
        After      = $parts
        Schema     = [pscustomobject]@{ Type = $type }
        Definition = $definition
    }
}
