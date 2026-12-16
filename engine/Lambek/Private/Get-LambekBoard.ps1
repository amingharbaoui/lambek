function Get-LambekBoard {
    # The blackboard where everything Lambek holds is put, with what it is and where it comes from
    if ($null -eq $script:Board) { $script:Board = [LambekBoard]::new() }
    return $script:Board
}
