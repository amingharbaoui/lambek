function Get-LambekProofLeaf {
    param([pscustomobject] $Fact)

    # What a thing deduced rests on in the end: the things and rules told, each once
    $leaves = [System.Collections.Generic.List[object]]::new()
    $walk = {
        param($item)
        if ($item.PSObject.Properties['Deduced'] -and $item.Deduced) { foreach ($basis in @($item.Basis)) { & $walk $basis } }
        elseif (-not $leaves.Contains($item)) { $leaves.Add($item) }
    }
    & $walk $Fact
    # (said in the order they were told)
    $board = Get-LambekBoard
    return @($leaves.ToArray() | Sort-Object -Stable { $entry = $board.Entry($_); if ($entry) { $entry.Id } else { [int]::MaxValue } })
}
