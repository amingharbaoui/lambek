function Clear-LambekReadCache {
    # What a message read is kept until the next message (the same sentence is read several times while it is
    # understood); a pack imported or a word learned changes how sentences read, so it forgets them too
    [CmdletBinding()]
    param()

    $script:ReadCache.Clear()
}
