function Test-LambekKept {
    # Whether what happens in a chat is kept for the next ones: what the user tells (Told), or the requests run and what
    # is learned from them (Requests). Never in an incognito chat, nor once the user turned it off in the settings; what
    # is written on the page of the memory is always kept
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Told', 'Requests')]
        [string] $What
    )

    if ($script:Incognito) { return $false }
    if ($What -eq 'Told' -and $script:NoteWritten) { return $true }
    return (Get-LambekSetting -Name "Keep$What" -Default $true) -eq $true
}
