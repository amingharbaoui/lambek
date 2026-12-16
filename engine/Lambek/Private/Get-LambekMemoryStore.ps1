function Get-LambekMemoryStore {
    [CmdletBinding()]
    param()

    # The confirmed requests, read once per session
    if ($null -eq $script:Memory) { $script:Memory = [LambekMemory]::Load($script:MemoryPath) }
    return $script:Memory
}
