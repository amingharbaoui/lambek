function Get-LambekExampleMemory {
    param([string] $Language)

    # The examples of the packs, as a memory of their own: "did you mean" works from the first day
    $index = Get-LambekActionIndex -Language $Language
    if (-not $index.PSObject.Properties['Memory']) {
        $memory = [LambekMemory]::new()
        foreach ($entry in $index.Entries) {
            if ($memory.Get([LambekMemory]::MakeId('example', $Language, $entry.Example, $entry.Action.Id))) { continue }
            $memory.Add('example', $entry.Example, $Language, [string[]] @($entry.Terms), [string[]] @($entry.Action.Id), $entry.Action.Id, 0) | Out-Null
        }
        $index | Add-Member -NotePropertyName Memory -NotePropertyValue $memory
    }
    return $index.Memory
}
