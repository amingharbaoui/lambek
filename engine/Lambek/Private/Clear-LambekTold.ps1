function Clear-LambekTold {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'The user asked for it in words: "forget what I told you".')]
    [CmdletBinding()]
    param()

    # "forget what I told you": the conversation and the journal are emptied. It cannot be undone
    (Get-LambekTold).Clear()
    (Get-LambekBoard).Clear()
    $script:LastProofs = $null
    $script:Derivations = $null
    $script:ProblemStores = $null
    $script:CategoryPending = $null
    $script:ToldJournal = [System.Collections.Generic.List[object]]::new()
    $script:ToldDoubt = 0
    if (Test-Path -LiteralPath $script:ToldPath -PathType Leaf) { Remove-Item -LiteralPath $script:ToldPath -Force }
    # (nor is anything of it left in memory: what the other chats were told goes with the journal, Clear-LambekForgottenTrace)
    if ($script:HostState -and $script:HostState.Contains('Told')) { foreach ($list in @($script:HostState['Told'].Values)) { $list.Clear() } }
    Clear-LambekForgottenTrace -Facts @() -Hashes ([System.Collections.Generic.HashSet[string]]::new())
}
