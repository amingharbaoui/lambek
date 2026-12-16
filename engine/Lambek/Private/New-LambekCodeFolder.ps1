function New-LambekCodeFolder {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'A private temporary folder, removed right after the check.')]
    param()

    $folder = Join-Path ([System.IO.Path]::GetTempPath()) "lambek-code-$([guid]::NewGuid().ToString('N'))"
    [void] [System.IO.Directory]::CreateDirectory($folder)
    return $folder
}
