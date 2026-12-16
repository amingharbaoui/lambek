function ConvertTo-LambekMcpCall {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [hashtable] $Action,

        [Parameter(Mandatory)]
        [System.Collections.IDictionary] $Parameters
    )

    $mcp = $Action.Mcp
    $arguments = [ordered]@{}
    $violations = [System.Collections.Generic.List[object]]::new()

    # Values in the JSON type of the schema
    foreach ($item in $mcp.Map) {
        if (-not $Parameters.Contains($item.Name)) { continue }
        $value = $Parameters[$item.Name]
        $text = Format-LambekValue -Value $value

        switch ($item.Type) {
            'integer' {
                $number = 0L
                if ([long]::TryParse($text, [System.Globalization.NumberStyles]::Integer, [cultureinfo]::InvariantCulture, [ref] $number)) { $arguments[$item.Property] = $number }
                else { $violations.Add((New-LambekMcpViolation "$($item.Property) must be a whole number.")) }
            }
            'number' {
                $number = 0.0
                if ([double]::TryParse($text, [System.Globalization.NumberStyles]::Float, [cultureinfo]::InvariantCulture, [ref] $number)) { $arguments[$item.Property] = $number }
                else { $violations.Add((New-LambekMcpViolation "$($item.Property) must be a number.")) }
            }
            'boolean' {
                if ($text -in 'true', 'false') { $arguments[$item.Property] = $text -eq 'true' }
                else { $violations.Add((New-LambekMcpViolation "$($item.Property) must be true or false.")) }
            }
            default {
                $arguments[$item.Property] = $text
            }
        }
    }

    # Input schema rules
    foreach ($violation in Test-LambekMcpArgument -Schema $mcp.Schema -Arguments $arguments) {
        $violations.Add($violation)
    }

    # The exact call, bound to the tool definition by its hash
    $call = [ordered]@{ server = $mcp.Server; tool = $mcp.Tool; arguments = $arguments; hash = $mcp.Hash }
    return [pscustomobject]@{
        Arguments  = $arguments
        Script     = $call | ConvertTo-Json -Depth 10 -Compress
        Violations = $violations.ToArray()
    }
}
