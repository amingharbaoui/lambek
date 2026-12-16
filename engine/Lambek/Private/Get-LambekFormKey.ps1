function Get-LambekFormKey {
    param([pscustomobject] $Request)

    # A sentence with its values taken out: "what is inside C:\Data" is "what is inside _path_".
    # Any kind of value has its mark (a place, a name, a number, a size, a duration), so nothing here is about files
    return "$($Request.Normalized)"
}
