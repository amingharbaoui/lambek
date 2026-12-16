function Get-LambekOneOrMany {
    param([object[]] $Items)

    # One value stays a value, several become a list
    if ($Items.Count -eq 1) { return $Items[0] }
    return , [object[]] $Items
}
