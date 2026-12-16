function Get-LambekMemoryTime {
    param([datetime] $Time = [datetime]::UtcNow)

    return ($Time.ToUniversalTime() - [datetime]::UnixEpoch).TotalSeconds
}
