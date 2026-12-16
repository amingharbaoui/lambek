function Get-LambekProposerStamp {
    param([string] $Path)

    # What tells a file changed: its name, size and time of writing
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return "$Path absent" }
    $file = Get-Item -LiteralPath $Path
    return "$($file.FullName) $($file.Length) $($file.LastWriteTimeUtc.Ticks)"
}
