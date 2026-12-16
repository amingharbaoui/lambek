function Add-LambekKindExtension {
    param([hashtable] $Kinds, [string] $Kind, [string] $Extension)

    $clean = $Extension.ToLowerInvariant()
    if ($clean -notmatch '^\.[a-z0-9]{1,10}$') { return }
    if (-not $Kinds.ContainsKey($Kind)) { $Kinds[$Kind] = [System.Collections.Generic.List[string]]::new() }
    $Kinds[$Kind].Add($clean)
}
