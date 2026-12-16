function Get-LambekFileField {
    param([object] $File, [string[]] $Name)

    # The first of the names the description has: a text is its own path, a table is read by key, an object by property
    if ($File -is [string]) {
        if ($Name -contains 'Path') { return $File }
        return $null
    }
    foreach ($key in $Name) {
        if ($File -is [System.Collections.IDictionary]) {
            if ($File.Contains($key) -and $null -ne $File[$key]) { return $File[$key] }
        }
        elseif ($File.PSObject.Properties[$key] -and $null -ne $File.PSObject.Properties[$key].Value) {
            return $File.PSObject.Properties[$key].Value
        }
    }
    return $null
}
