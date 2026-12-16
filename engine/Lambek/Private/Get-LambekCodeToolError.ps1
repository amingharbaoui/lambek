function Get-LambekCodeToolError {
    param([string] $Text, [string] $Folder, [string] $Pattern)

    # The line that names the error, without the name of the temporary folder
    $line = @($Text -split "`n" | Where-Object { $_ -match $Pattern } | Select-Object -First 1)
    $where = ''
    if ($Text -match 'program\.js:(?<line>\d+)') { $where = "line $($Matches['line']): " }
    return ($where + "$line".Trim()).Replace($Folder, '')
}
