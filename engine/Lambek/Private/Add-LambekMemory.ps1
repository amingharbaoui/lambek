function Add-LambekMemory {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan
    )

    # Nothing is kept from an incognito chat, nor when the user turned it off
    if (-not (Test-LambekKept -What 'Requests')) { return }

    $steps = foreach ($step in $Plan.Steps) {
        $values = [ordered]@{}
        foreach ($name in $step.Parameters.Keys) { $values[$name] = Format-LambekValue -Value $step.Parameters[$name] }
        [ordered]@{ Action = $step.Action; Parameters = $values }
    }
    $payload = ConvertTo-Json -InputObject @{ Steps = @($steps) } -Compress -Depth 5
    $said = Get-LambekMemoryTerm -Text $Plan.Original -Language $Plan.Steps[0].Language

    $memory = Get-LambekMemoryStore
    $before = $memory.Count
    $time = Get-LambekMemoryTime
    $item = $memory.Add('run', $Plan.Original, $said.Language, $said.Terms, (Get-LambekPlanStructure -Plan $Plan), $payload, $time)

    # A new memory is written whole, one used again only gets its new use
    $line = [LambekMemory]::UseLine($item.Id, $time)
    if ($memory.Count -gt $before) { $line = [LambekMemory]::Line($item) }
    try { [LambekMemory]::Append($script:MemoryPath, $line) }
    catch { Write-Warning "The memory could not be written: $($_.Exception.Message)" }
    return $item
}
