function Get-LambekDayFormat {
    # How the user wants days written: system, words, dmy, mdy or iso. In the app, as this computer writes them until
    # something else is chosen; in words elsewhere, so an answer is the same on every computer
    [CmdletBinding()]
    [OutputType([string])]
    param()

    $choice = [string] (Get-LambekSetting -Name 'DateFormat' -Default '')
    if ($choice -in 'system', 'words', 'dmy', 'mdy', 'iso') { return $choice }
    if ($script:HostWriter) { return 'system' }
    return 'words'
}
