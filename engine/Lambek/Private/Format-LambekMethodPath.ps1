function Format-LambekMethodPath {
    param([string] $Path)

    # A path with a space is said in quotes, so the step reads it whole
    if ($Path -match '\s') { return '"' + $Path + '"' }
    return $Path
}
