function Get-LambekPursuitStore {
    [CmdletBinding()]
    param()

    # What each unknown word may mean, read once per session
    if ($null -eq $script:Pursuit) {
        $text = ''
        if (Test-Path -LiteralPath $script:PursuitPath -PathType Leaf) { $text = [IO.File]::ReadAllText($script:PursuitPath) }
        try { $script:Pursuit = [LambekPursuit]::Load($text) }
        catch {
            Write-Warning "The words being learned in $script:PursuitPath could not be read: $($_.Exception.Message)"
            $script:Pursuit = [LambekPursuit]::new()
        }
    }
    return $script:Pursuit
}
