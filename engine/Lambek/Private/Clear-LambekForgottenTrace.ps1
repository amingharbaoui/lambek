function Clear-LambekForgottenTrace {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'The user asked for it in words: "forget that Rex is a dog".')]
    param([object[]] $Facts, [System.Collections.Generic.HashSet[string]] $Hashes)

    # What is forgotten leaves no trace in memory either (the test of the canary: a name never seen, told, used,
    # forgotten, then looked for everywhere): not in what the other chats of the app were told, where the same line of
    # the journal was read; not in the readings kept to go faster, keyed by the words said; not in the plans the app
    # keeps, the message not understood kept for the next one, or the question waiting for its answer, which may say
    # it or what was concluded from it. A plan kept is dropped whole: what it rests on cannot be told apart
    if ($script:HostState -and $script:HostState.Contains('Told')) {
        foreach ($list in @($script:HostState['Told'].Values)) {
            for ($i = $list.Count - 1; $i -ge 0; $i--) {
                $one = $list[$i]
                $hash = $(if ($one.PSObject.Properties['Hash'] -and $one.Hash) { "$($one.Hash)" } else { '' })
                if (@($Facts | Where-Object { [object]::ReferenceEquals($_, $one) }).Count -gt 0 -or ($hash -and $Hashes.Contains($hash))) { $list.RemoveAt($i) }
            }
        }
    }
    # (what the other chats concluded, and the proof of their last answer, may rest on it: they go, and are worked out
    # again from what is still told when asked; this chat keeps its own, to say what fell with it)
    $here = Get-LambekTold
    foreach ($kept in @($script:Derivations, $script:LastProofs)) {
        if ($null -eq $kept) { continue }
        foreach ($chat in @($kept.Keys)) { if (-not [object]::ReferenceEquals($chat, $here)) { [void] $kept.Remove($chat) } }
    }
    $script:ReadCache.Clear()
    $script:CategoryReadings = $null
    $script:SpeechReadings = $null
    $script:CategoryPending = $null
    # (nor in the world the last question was asked of, which holds the names that were told)
    $script:WorldUnread.Clear()
    if ($script:AskedWorld) { $script:AskedWorld.Forget() }
    if ($script:HostState) {
        $script:HostState.Plans.Clear()
        if ($script:HostState.Contains('Failed')) { $script:HostState['Failed'].Clear() }
    }
    $script:ForgotTold = $true
}
