function Test-LambekCategoryWording {
    param([string] $Text)

    # Only words: letters, and figures only in a word that has letters too ("XR-200"), never a number alone
    if ($Text -notmatch "^[\p{L}\p{N}'\u2019 -]+$") { return $false }
    foreach ($word in @($Text -split '\s+' | Where-Object { $_ })) { if ($word -match '\p{N}' -and $word -notmatch '\p{L}') { return $false } }
    return $true
}
